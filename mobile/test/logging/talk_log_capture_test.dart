import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/talk/talk_copy.dart';
import 'package:voxa/presentation/screens/talk/talk_screen.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/assistant_harness.dart' show settleAssistant;
import '../helpers/capture_errors.dart';
import '../helpers/fakes.dart';
import '../helpers/talk_fakes.dart';
import '../helpers/voice_fakes.dart';
import '../helpers/widget_harness.dart';

/// Privacy (spec 011 AC17, knowledge/security.md): a whole Talk loop through
/// the real Dio stack (debug logger on), with a barge-in, a server error that
/// echoes the spoken words and recognizer errors, writes no transcript,
/// partial or reply to any log sink. Talk states, announcements and speech
/// events are logged on purpose to prove they hold no words.
const _partial = 'SENTINEL-TALK-PARTIAL-3f8';
const _spoken = 'SENTINEL-TALK-SPOKEN-a41';
const _afterBargeIn = 'SENTINEL-TALK-AGAIN-9d0';
const _reply = 'SENTINEL-TALK-REPLY-c27';
const _secrets = [_partial, _spoken, _afterBargeIn, _reply];
const _conversationId = '7b2e1d5f-3c8a-4e6b-8d71-1f9e2c3b4a5d';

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
    if (content.contains(_afterBargeIn)) {
      // Worst case: the server echoes the user's words in its error.
      return jsonResponse(
        503,
        errorJson('AI_PROVIDER_BUSY', 'busy while answering "$content"'),
      );
    }
    final answer = '$_reply is a long enough first sentence. And a second one.';
    final done = jsonEncode({
      'userMessage': _message('u1', 'USER', content),
      'assistantMessage': _message('a1', 'ASSISTANT', answer),
      'conversation': {
        'id': _conversationId,
        'title': content,
        'createdAt': '2026-12-07T10:00:00Z',
        'updatedAt': '2026-12-07T10:00:01Z',
      },
    });
    return ResponseBody.fromString(
      'event:delta\ndata:${jsonEncode({'text': '$_reply is a long '})}\n\n'
      ':keepalive\n\n'
      'event:delta\ndata:${jsonEncode({'text': 'enough first sentence. '})}\n\n'
      'event:delta\ndata:${jsonEncode({'text': 'And a second one.'})}\n\n'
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

Future<(VoiceFakes, ProviderContainer)> _pump(
  WidgetTester tester, {
  FakeSpeechInput? input,
}) async {
  final voice = VoiceFakes(input: input);
  final usage = TestUsage(chatUsage(0, 50));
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
      usageProvider.overrideWith(() => usage),
      ...voice.overrides,
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: AppRoutes.talkPath(_conversationId),
    routes: [
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) =>
            AssistantScreen(conversationId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: AppRoutes.talk,
            builder: (_, state) =>
                TalkScreen(conversationId: state.pathParameters['id']!),
          ),
        ],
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
  return (voice, container);
}

/// Says [words] into the open mic, with a partial first.
Future<void> _say(WidgetTester tester, FakeSpeechInput input, String words) =>
    _settle(tester, () {
      input
        ..partial('$_partial $words')
        ..finalResult('$words please now')
        ..end();
    });

Future<void> _settle(WidgetTester tester, void Function() act) async {
  act();
  await settleAssistant(tester);
}

TalkPhase _phase(ProviderContainer container) =>
    container.read(talkViewModelProvider(_conversationId)).phase;

void main() {
  testWidgets('a Talk loop logs no transcript or reply', (tester) async {
    late VoiceFakes voice;
    late ProviderContainer container;
    final logs = await captureErrors(() async {
      (voice, container) = await _pump(tester);
      container.listen(talkViewModelProvider(_conversationId), (_, next) {
        debugPrint('talk state: $next');
        debugPrint('announce: ${announcementFor(next)}');
      });
      expect(_phase(container), TalkPhase.listening);

      // 1. Spoken question; the streamed reply is read sentence by sentence.
      await _say(tester, voice.input, _spoken);
      expect(_phase(container), TalkPhase.speaking);
      expect(voice.output.spoken.first, contains(_reply));

      // 2. Barge-in: a tap stops the voice and opens the mic.
      await tester.tap(find.byType(TalkScreen));
      await settleAssistant(tester);
      expect(_phase(container), TalkPhase.listening);

      // 3. Recognizer errors with words already heard; Retry reopens the mic.
      // (noSpeech sends the words heard, like a final; unavailable ends.)
      for (final kind in const [
        SpeechErrorKind.networkRequired,
        SpeechErrorKind.other,
      ]) {
        await _settle(tester, () {
          voice.input
            ..partial(_partial)
            ..error(kind);
        });
        if (_phase(container) == TalkPhase.error) {
          await tester.tap(find.text(StateView.retryLabel));
          await settleAssistant(tester);
        }
        expect(_phase(container), TalkPhase.listening);
      }

      // 4. A question the server rejects, echoing the words.
      await _say(tester, voice.input, _afterBargeIn);
      expect(_phase(container), TalkPhase.error);

      // Event and exception strings, as a developer might log them.
      for (final event in const <SpeechEvent>[
        SpeechPartial(_partial),
        SpeechFinal(_spoken),
        SpeechError(SpeechErrorKind.other),
      ]) {
        debugPrint('event: $event');
      }
      debugPrint(
        'uncaught: ${ErrorReporting.describe(StateError('heard $_spoken'))}',
      );
      await tester.tap(find.byTooltip(TalkCopy.backToChat));
      await settleAssistant(tester);
    });

    // The paths ran and were logged ...
    expect(logs.all, contains('*** DioException ***'));
    expect(logs.all, contains('statusCode: 503'));
    expect(logs.all, contains('talk state: TalkState(phase: speaking'));
    expect(logs.all, contains('talk state: TalkState(phase: error'));
    expect(logs.all, contains('announce: '));
    // ... and no line holds what was said or answered.
    expectNoSecrets(logs.all, _secrets);
  });

  testWidgets('negative control: a recognizer that logs words is caught', (
    tester,
  ) async {
    final leaky = _LeakySpeechInput();
    final logs = await captureErrors(() async {
      await _pump(tester, input: leaky);
      await _say(tester, leaky, _spoken);
    });
    expect(
      () => expectNoSecrets(logs.all, _secrets),
      throwsA(isA<TestFailure>()),
    );
  });
}
