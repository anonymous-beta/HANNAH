
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hannah/core/sse_decoder.dart';

void main() {
  group('SSE decoder', () {
    test('decodes a complete event', () {
      final decoder = SseDecoder();

      final events = decoder.add(
        utf8.encode('data: hello\n\n'),
      );

      expect(events, hasLength(1));
      expect(events.first.data, 'hello');
    });

    test('handles fragmented events', () {
      final decoder = SseDecoder();

      final first = decoder.add(
        utf8.encode('data: hel'),
      );

      final second = decoder.add(
        utf8.encode('lo\n\n'),
      );

      expect(first, isEmpty);
      expect(second, hasLength(1));
      expect(second.first.data, 'hello');
    });

    test('handles multiple events in one chunk', () {
      final decoder = SseDecoder();

      final events = decoder.add(
        utf8.encode(
          'data: first\n\ndata: second\n\n',
        ),
      );

      expect(events, hasLength(2));
      expect(events[0].data, 'first');
      expect(events[1].data, 'second');
    });

    test('ignores comment lines', () {
      final decoder = SseDecoder();

      final events = decoder.add(
        utf8.encode(': heartbeat\ndata: response\n\n'),
      );

      expect(events, hasLength(1));
      expect(events.first.data, 'response');
    });

    test('supports event names', () {
      final decoder = SseDecoder();

      final events = decoder.add(
        utf8.encode(
          'event: content_block_delta\n'
          'data: {"type":"content_block_delta"}\n\n',
        ),
      );

      expect(events.first.event, 'content_block_delta');
    });
  });
}
