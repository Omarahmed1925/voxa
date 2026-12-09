import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/assistant_harness.dart' show settleAssistant;
import '../helpers/capture_errors.dart';
import '../helpers/fakes.dart';
import '../helpers/voice_fakes.dart';
import '../helpers/widget_harness.dart';

/// Privacy (spec 005, knowledge/security.md): a full voice round trip through
/// the real Dio stack (debug logger on) writes no transcript, partial or
/// reply to any log sink, also when the server's error message echoes the
/// spoken text. Event and state `toString`s are logged on purpose here to
/// prove they hold no text.
const _partial = 'SENTINEL-PARTIAL-51e';
const _spoken = 'SENTINEL-SPOKEN-7c1';
const _secondSpoken = 'SENTINEL-AGAIN-0b9';
const _reply = 'SENTINEL-REPLY-4d2';
const _secrets = [_partial, _spoken, _secondSpoken, _reply];
const _conversationId = '6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d';

Map<String, dynamic> _message(String id, String role, String content) => {
  'id': id,
  'role': role,
  'type': 'TEXT',
  'content': content,
  'createdAt': '2026-12-07T10:00:0${id.length % 10}Z',
};

ResponseBody _handle(RequestOptions options) {
  if (options.method == 'GET' &&
      options.path == ApiEndpoints.messages(_conversationId)) {
    return jsonResponse(200, {'items': <Object>[], 'hasMore': false});
  }
  if (options.path == ApiEndpoints.assistStream(_conversationId)) {
    final body = options.data is String
        ? jsonDecode(options.data as String) as Map<String, dynamic>
        : options.data as Map<String, dynamic>;
    final content = body['content'] as String;
    if (content.contains(_secondSpoken)) {
      // Worst case: the server echoes the user's words in its error.
      return jsonResponse(
        503,
        errorJson('AI_PROVIDER_BUSY', 'busy while answering "$content"'),
      );
    }
    // The streamed reply (spec 006): deltas, a heartbeat, then done.
    final done = jsonEncode({
      'userMessage': _message('u1', 'USER', content),
      'assistantMessage': _message('a1', 'ASSISTANT', '$_reply for you'),
      'conversation': {
        'id': _conversationId,
        'title': content,
        'createdAt': '2026-12-07T10:00:00Z',
        'updatedAt': '2026-12-07T10:00:01Z',
      },
    });
    return ResponseBody.fromString(
      'event:delta\ndata:${jsonEncode({'text': _reply})}\n\n'
      ':keepalive\n\n'
      'event:delta\ndata:${jsonEncode({'text': ' for you'})}\n\n'
      'event:done\ndata:$done\n\n',
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }
  return jsonResponse(404, errorJson('NOT_FOUND'));
}

/// A recognizer stub that logs what it hears: the negative control.
class _LeakySpeechInput extends FakeSpeechInput {
  @override
  void partial(String text) {
    debugPrint('heard: $text');
    super.partial(text);
  }
}

Future<VoiceFakes> _pump(WidgetTester tester, {FakeSpeechInput? input}) async {
  final voice = VoiceFakes(input: input);
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(
        InMemoryTokenStorage(accessToken: 'a', refreshToken: 'r'),
      ),
      refreshDioProvider.overrideWith(
        (ref) =>
            DioFactory.createRefreshClient(baseUrl: 'http://stub.test')
              ..httpClientAdapter = StubAdapter(_handle),
      ),
      dioProvider.overrideWith(
        (ref) => DioFactory.create(
          baseUrl: 'http://stub.test',
          refreshClient: ref.watch(refreshDioProvider),
          tokenStorage: ref.watch(tokenStorageProvider),
          sessionEvents: ref.watch(sessionEventsProvider),
        )..httpClientAdapter = StubAdapter(_handle),
      ),
      ...voice.overrides,
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/chat',
    routes: [
      GoRoute(
        path: '/chat',
        builder: (_, _) =>
            const AssistantScreen(conversationId: _conversationId),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpThemed(
    tester,
    const SizedBox(),
    router: router,
    wrap: (app) => UncontrolledProviderScope(container: container, child: app),
  );
  await settleAssistant(tester);
  return voice;
}

Future<void> _speak(
  WidgetTester tester,
  FakeSpeechInput input,
  String words,
) async {
  await tester.tap(find.byTooltip(VoiceCopy.startVoice));
  await settleAssistant(tester);
  input.partial('$_partial $words');
  await settleAssistant(tester);
  input.finalResult('$words please');
  await settleAssistant(tester);
}

void main() {
  testWidgets('a voice round trip logs no transcript or reply', (tester) async {
    late VoiceFakes voice;
    final states = <String>[];
    final logs = await captureErrors(() async {
      voice = await _pump(tester);
      final element = tester.element(find.byType(AssistantScreen));
      final container = ProviderScope.containerOf(element);
      container.listen(
        voiceViewModelProvider(_conversationId),
        (_, next) => debugPrint('voice state: $next'),
      );

      // 1. Spoken question, reply read aloud.
      await _speak(tester, voice.input, _spoken);
      expect(voice.output.spoken.single, contains(_reply));
      voice.output.finishSpeaking();
      await settleAssistant(tester);

      // 2. A second question the server rejects, echoing the words.
      await _speak(tester, voice.input, _secondSpoken);
      expect(find.text(StateView.retryLabel), findsOneWidget);

      // 3. Recognizer errors, with words already heard.
      for (final kind in SpeechErrorKind.values) {
        await tester.tap(find.byTooltip(VoiceCopy.startVoice));
        await settleAssistant(tester);
        voice.input
          ..partial(_partial)
          ..error(kind);
        await settleAssistant(tester);
      }

      // Event and state strings, as a developer might log them.
      for (final event in const <SpeechEvent>[
        SpeechPartial(_partial),
        SpeechFinal(_spoken),
        SpeechStopped(),
        SpeechError(SpeechErrorKind.other),
        SpeechEnded(),
      ]) {
        debugPrint('event: $event');
      }
      states.add('${container.read(voiceViewModelProvider(_conversationId))}');
      debugPrint(states.single);
      debugPrint(
        'uncaught: ${ErrorReporting.describe(StateError('heard $_spoken'))}',
      );
    });

    // The paths ran and were logged ...
    expect(logs.all, contains('*** DioException ***'));
    expect(logs.all, contains('statusCode: 503'));
    expect(logs.all, contains('voice state: VoiceState(phase: sending'));
    expect(logs.all, contains('event: SpeechPartial'));
    // ... and no line holds what was said or answered.
    expectNoSecrets(logs.all, _secrets);
  });

  testWidgets('negative control: a recognizer that logs words is caught', (
    tester,
  ) async {
    final leaky = _LeakySpeechInput();
    final logs = await captureErrors(() async {
      await _pump(tester, input: leaky);
      await _speak(tester, leaky, _spoken);
    });
    expect(
      () => expectNoSecrets(logs.all, _secrets),
      throwsA(isA<TestFailure>()),
    );
  });
}
