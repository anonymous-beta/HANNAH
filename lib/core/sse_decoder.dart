import 'dart:convert';

class SseEvent {
  const SseEvent({
    required this.data,
    this.event,
    this.id,
  });

  final String data;
  final String? event;
  final String? id;
}

class SseDecoder {
  String _buffer = '';
  String _data = '';
  String? _event;
  String? _id;
  bool _closed = false;

  List<SseEvent> add(List<int> bytes) {
    if (_closed || bytes.isEmpty) {
      return const [];
    }

    _buffer += utf8.decode(bytes, allowMalformed: true);

    final output = <SseEvent>[];

    while (true) {
      final newline = _buffer.indexOf('\n');

      if (newline < 0) {
        break;
      }

      var line = _buffer.substring(0, newline);
      _buffer = _buffer.substring(newline + 1);

      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }

      if (line.isEmpty) {
        final event = _dispatch();

        if (event != null) {
          output.add(event);
        }

        continue;
      }

      if (line.startsWith(':')) {
        continue;
      }

      final separator = line.indexOf(':');

      final field = separator < 0
          ? line
          : line.substring(0, separator);

      var value = separator < 0
          ? ''
          : line.substring(separator + 1);

      if (value.startsWith(' ')) {
        value = value.substring(1);
      }

      switch (field) {
        case 'data':
          _data += '$value\n';
          break;

        case 'event':
          _event = value;
          break;

        case 'id':
          if (!value.contains('\u0000')) {
            _id = value;
          }
          break;

        case 'retry':
          // Retry timing is intentionally not managed here.
          break;

        default:
          // Ignore unknown SSE fields.
          break;
      }
    }

    return output;
  }

  SseEvent? _dispatch() {
    if (_data.isEmpty && _event == null) {
      return null;
    }

    final event = SseEvent(
      data: _data.isEmpty
          ? ''
          : _data.substring(0, _data.length - 1),
      event: _event,
      id: _id,
    );

    _data = '';
    _event = null;

    return event;
  }

  List<SseEvent> close() {
    if (_closed) {
      return const [];
    }

    _closed = true;

    final output = <SseEvent>[];

    if (_buffer.isNotEmpty) {
      var line = _buffer;

      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }

      if (line.startsWith(':')) {
        // Comment line; ignore it.
      } else {
        final separator = line.indexOf(':');

        final field = separator < 0
            ? line
            : line.substring(0, separator);

        var value = separator < 0
            ? ''
            : line.substring(separator + 1);

        if (value.startsWith(' ')) {
          value = value.substring(1);
        }

        switch (field) {
          case 'data':
            _data += '$value\n';
            break;

          case 'event':
            _event = value;
            break;

          case 'id':
            if (!value.contains('\u0000')) {
              _id = value;
            }
            break;

          default:
            break;
        }
      }
    }

    _buffer = '';

    final event = _dispatch();

    if (event != null) {
      output.add(event);
    }

    return output;
  }
}
