import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'provider_error.dart';
import 'sse_decoder.dart';

enum StreamingProvider {
  openaiCompatible,
  anthropic,
}

class StreamingTurn {
  const StreamingTurn({
    required this.role,
    required this.content,
  });

  final String role;
  final String content;

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
      };
}

class StreamingRequest {
  const StreamingRequest({
    required this.provider,
    required this.endpoint,
    required this.apiKey,
    required this.model,
    required this.systemPrompt,
    required this.messages,
    this.maxTokens = 2048,
    this.temperature,
  });

  final StreamingProvider provider;
  final Uri endpoint;
  final String apiKey;
  final String model;
  final String systemPrompt;
  final List<StreamingTurn> messages;
  final int maxTokens;
  final double? temperature;
}

class StreamingProviderClient {
  StreamingProviderClient({
    http.Client? client,
  }) : _client = client ?? http.Client();

  final http.Client _client;

  bool _closed = false;

  Stream<String> generate(
    StreamingRequest request, {
    Duration timeout = const Duration(minutes: 3),
  }) async* {
    if (_closed) {
      throw const ProviderError(
        type: ProviderErrorType.cancelled,
        message: 'Streaming client is closed.',
      );
    }

    if (request.apiKey.trim().isEmpty ||
        request.model.trim().isEmpty) {
      throw const ProviderError(
        type: ProviderErrorType.invalidConfiguration,
        message: 'API key and model ID are required.',
      );
    }

    if (!request.endpoint.isAbsolute ||
        (request.endpoint.scheme != 'https' &&
            request.endpoint.scheme != 'http')) {
      throw const ProviderError(
        type: ProviderErrorType.invalidConfiguration,
        message: 'The provider endpoint is not a valid HTTP URL.',
      );
    }

    if (request.messages.isEmpty) {
      throw const ProviderError(
        type: ProviderErrorType.invalidConfiguration,
        message: 'At least one conversation message is required.',
      );
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream',
    };

    final Map<String, dynamic> body;

    switch (request.provider) {
      case StreamingProvider.openaiCompatible:
        headers['Authorization'] = 'Bearer ${request.apiKey}';

        body = {
          'model': request.model,
          'stream': true,
          'messages': [
            if (request.systemPrompt.trim().isNotEmpty)
              {
                'role': 'system',
                'content': request.systemPrompt,
              },
            ...request.messages.map((item) => item.toJson()),
          ],
          'max_tokens': request.maxTokens,
          'stream_options': {
            'include_usage': true,
          },
          if (request.temperature != null)
            'temperature': request.temperature,
        };
        break;

      case StreamingProvider.anthropic:
        headers.addAll({
          'x-api-key': request.apiKey,
          'anthropic-version': '2023-06-01',
        });

        body = {
          'model': request.model,
          'stream': true,
          'max_tokens': request.maxTokens,
          'system': request.systemPrompt,
          'messages': request.messages.map(
            (item) => item.toJson(),
          ).toList(),
          if (request.temperature != null)
            'temperature': request.temperature,
        };
        break;
    }

    final outgoing = http.Request(
      'POST',
      request.endpoint,
    );

    outgoing.headers.addAll(headers);
    outgoing.body = jsonEncode(body);

    http.StreamedResponse response;

    try {
      response = await _client.send(outgoing).timeout(
        const Duration(seconds: 45),
      );
    } on TimeoutException {
      throw const ProviderError(
        type: ProviderErrorType.timeout,
        message: 'Connection timed out.',
        retryable: true,
      );
    } on ProviderError {
      rethrow;
    } catch (error) {
      if (_closed) {
        throw const ProviderError(
          type: ProviderErrorType.cancelled,
          message: 'Generation cancelled.',
        );
      }

      throw ProviderError(
        type: ProviderErrorType.network,
        message: 'Network request failed: $error',
        retryable: true,
      );
    }

    if (_closed) {
      throw const ProviderError(
        type: ProviderErrorType.cancelled,
        message: 'Generation cancelled.',
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      String errorBody;

      try {
        errorBody = await response.stream
            .transform(utf8.decoder)
            .join();
      } catch (_) {
        errorBody = 'Unable to read provider error response.';
      }

      throw ProviderError.fromHttp(
        response.statusCode,
        _extractError(errorBody),
      );
    }

    final decoder = SseDecoder();

    try {
      await for (final chunk in response.stream.timeout(
        timeout,
        onTimeout: (sink) {
          sink.addError(
            const ProviderError(
              type: ProviderErrorType.timeout,
              message: 'The provider stopped sending data.',
              retryable: true,
            ),
          );
          sink.close();
        },
      )) {
        if (_closed) {
          throw const ProviderError(
            type: ProviderErrorType.cancelled,
            message: 'Generation cancelled.',
          );
        }

        final events = decoder.add(chunk);

        for (final event in events) {
          if (_closed) {
            throw const ProviderError(
              type: ProviderErrorType.cancelled,
              message: 'Generation cancelled.',
            );
          }

          final delta = _extractDelta(
            request.provider,
            event,
          );

          if (delta != null && delta.isNotEmpty) {
            yield delta;
          }
        }
      }

      if (_closed) {
        throw const ProviderError(
          type: ProviderErrorType.cancelled,
          message: 'Generation cancelled.',
        );
      }

      for (final event in decoder.close()) {
        final delta = _extractDelta(
          request.provider,
          event,
        );

        if (delta != null && delta.isNotEmpty) {
          yield delta;
        }
      }
    } on ProviderError {
      rethrow;
    } on TimeoutException {
      throw const ProviderError(
        type: ProviderErrorType.timeout,
        message: 'The provider stopped responding.',
        retryable: true,
      );
    } catch (error) {
      if (_closed) {
        throw const ProviderError(
          type: ProviderErrorType.cancelled,
          message: 'Generation cancelled.',
        );
      }

      throw ProviderError(
        type: ProviderErrorType.network,
        message: 'Streaming response failed: $error',
        retryable: true,
      );
    }
  }

  String? _extractDelta(
    StreamingProvider provider,
    SseEvent event,
  ) {
    if (event.data.isEmpty || event.data == '[DONE]') {
      return null;
    }

    Map<String, dynamic> data;

    try {
      final decoded = jsonDecode(event.data);

      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      data = decoded;
    } catch (_) {
      return null;
    }

    if (provider == StreamingProvider.openaiCompatible) {
      if (data['error'] != null) {
        final error = data['error'];

        final message = error is Map
            ? error['message']?.toString()
            : error.toString();

        throw ProviderError(
          type: ProviderErrorType.invalidResponse,
          message: message ?? 'The provider returned an error.',
        );
      }

      final choices = data['choices'];

      if (choices is! List || choices.isEmpty) {
        return null;
      }

      final firstChoice = choices.first;

      if (firstChoice is! Map) {
        return null;
      }

      final delta = firstChoice['delta'];

      if (delta is! Map) {
        return null;
      }

      final content = delta['content'];

      if (content is String) {
        return content;
      }

      if (content is List) {
        final buffer = StringBuffer();

        for (final item in content) {
          if (item is Map && item['type'] == 'text') {
            final text = item['text'];

            if (text is String) {
              buffer.write(text);
            }
          }
        }

        return buffer.toString();
      }

      return null;
    }

    if (event.event == 'error' || data['type'] == 'error') {
      final error = data['error'];

      final message = error is Map
          ? error['message']?.toString()
          : null;

      throw ProviderError(
        type: ProviderErrorType.invalidResponse,
        message: message ?? 'Anthropic returned an error.',
      );
    }

    if (data['type'] == 'content_block_delta') {
      final delta = data['delta'];

      if (delta is Map && delta['type'] == 'text_delta') {
        final text = delta['text'];

        if (text is String) {
          return text;
        }
      }
    }

    return null;
  }

  String _extractError(String body) {
    try {
      final decoded = jsonDecode(body);

      if (decoded is Map) {
        final error = decoded['error'];

        if (error is Map) {
          return error['message']?.toString() ??
              'Provider request failed.';
        }

        if (error is String) {
          return error;
        }

        final message = decoded['message'];

        if (message is String) {
          return message;
        }
      }
    } catch (_) {
      // The provider may return a plain-text error.
    }

    final trimmed = body.trim();

    if (trimmed.isEmpty) {
      return 'The provider returned HTTP error status.';
    }

    return trimmed.length > 400
        ? trimmed.substring(0, 400)
        : trimmed;
  }

  void close() {
    if (_closed) {
      return;
    }

    _closed = true;
    _client.close();
  }
}
