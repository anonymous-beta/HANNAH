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

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream',
    };

    final Map<String, dynamic> body;

    switch (request.provider) {
      case StreamingProvider.openaiCompatible:
        headers['Authorization'] =
            'Bearer ${request.apiKey}';

        body = {
          'model': request.model,
          'stream': true,
          'messages': [
            {
              'role': 'system',
              'content': request.systemPrompt,
            },
            ...request.messages.map(
              (item) => item.toJson(),
            ),
          ],
          'max_tokens': request.maxTokens,
          'stream_options': {
            'include_usage': true,
          },
          if (request.temperature != null)
            'temperature': request.temperature,
        };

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
      throw ProviderError(
        type: ProviderErrorType.network,
        message: 'Network request failed: $error',
        retryable: true,
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      final errorBody = await response.stream
          .transform(utf8.decoder)
          .join();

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
        },
      )) {
        if (_closed) {
          throw const ProviderError(
            type: ProviderErrorType.cancelled,
            message: 'Generation cancelled.',
          );
        }

        for (final event in decoder.add(chunk)) {
          final delta = _extractDelta(
            request.provider,
            event,
          );

          if (delta != null && delta.isNotEmpty) {
            yield delta;
          }
        }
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
    }
  }

  String? _extractDelta(
    StreamingProvider provider,
    SseEvent event,
  ) {
    if (event.data.isEmpty ||
        event.data == '[DONE]') {
      return null;
    }

    Map<String, dynamic> data;

    try {
      data = jsonDecode(event.data)
          as Map<String, dynamic>;
    } catch (_) {
      return null;
    }

    if (provider == StreamingProvider.openaiCompatible) {
      final choices = data['choices'] as List? ?? [];

      if (choices.isEmpty) return null;

      final delta =
          (choices.first as Map)['delta'] as Map?;

      final content = delta?['content'];

      if (content is String) return content;

      if (content is List) {
        return content
            .whereType<Map>()
            .where((item) => item['type'] == 'text')
            .map((item) => item['text'] ?? '')
            .join();
      }

      return null;
    }

    if (event.event == 'error' ||
        data['type'] == 'error') {
      final error = data['error'] as Map?;

      throw ProviderError(
        type: ProviderErrorType.invalidResponse,
        message: error?['message']?.toString() ??
            'Anthropic returned an error.',
      );
    }

    if (data['type'] == 'content_block_delta') {
      final delta = data['delta'] as Map?;

      if (delta?['type'] == 'text_delta') {
        return delta?['text'] as String?;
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
      }
    } catch (_) {}

    return body.length > 400
        ? body.substring(0, 400)
        : body;
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
