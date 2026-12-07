import 'dart:async';
import 'dart:convert';

/// One Server-Sent Event. [event] is `message` when the server named none.
class SseEvent {
  const SseEvent({required this.event, required this.data});

  final String event;

  /// May hold user data (reply text): never logged.
  final String data;

  @override
  String toString() => 'SseEvent(event: $event)';
}

/// Bytes to events, per the HTML spec's event-stream interpretation
/// (html.spec.whatwg.org, "Server-sent events"): UTF-8; lines end with CRLF,
/// LF or CR (also when split across chunks); `:` lines are comments
/// (heartbeats); one space after the field colon is dropped; several `data`
/// lines join with LF; a blank line dispatches; an event without `data` is
/// ignored; an unterminated event at the end of the stream is discarded.
/// Hand-written on purpose: SSE packages use `package:http` and would bypass
/// the dio auth and error interceptors (research 006 section 3).
class SseParser extends StreamTransformerBase<List<int>, SseEvent> {
  const SseParser();

  @override
  Stream<SseEvent> bind(Stream<List<int>> stream) async* {
    String? event;
    final data = StringBuffer();
    var hasData = false;
    // bind, not transform: dio hands a Stream<Uint8List>, and transform's
    // reified type check would reject the List<int> decoder.
    final lines = const LineSplitter().bind(utf8.decoder.bind(stream));
    await for (final line in lines) {
      if (line.isEmpty) {
        if (hasData) {
          yield SseEvent(event: event ?? 'message', data: data.toString());
        }
        event = null;
        data.clear();
        hasData = false;
        continue;
      }
      if (line.startsWith(':')) continue;
      final colon = line.indexOf(':');
      final field = colon < 0 ? line : line.substring(0, colon);
      var value = colon < 0 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      switch (field) {
        case 'event':
          event = value;
        case 'data':
          if (hasData) data.write('\n');
          data.write(value);
          hasData = true;
        default:
        // id, retry and unknown fields: not used (no reconnect for a POST).
      }
    }
  }
}
