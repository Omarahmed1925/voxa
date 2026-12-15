import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';

import '../../helpers/talk_fakes.dart';
import '../../helpers/voice_fakes.dart';

/// Spec 011: the Talk loop's state machine with fake STT/TTS and a fake chat
/// stream through the real ChatViewModel. Runs under the widget tester's
/// fake clock (the 1 s mic gap, finalize timeout).
const _id = 'c1';
const _first = 'Here is the first sentence of the reply.';
const _second = ' And this is the second sentence, a bit longer.';

late TalkFakes fakes;
late ProviderContainer container;

TalkViewModel vm() => container.read(talkViewModelProvider(_id).notifier);
TalkState talk() => container.read(talkViewModelProvider(_id));
ChatState chat() => container.read(chatViewModelProvider(_id)).requireValue;

Future<void> flush(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

Future<void> open(
  WidgetTester tester, {
  FakeSpeechInput? input,
  FakeSpeechOutput? output,
  Usage? usage,
  bool manualStreams = true,
  void Function(TalkFakes fakes)? setUp,
}) async {
  fakes = TalkFakes(
    input: input,
    output: output,
    usage: usage,
    manualStreams: manualStreams,
  );
  setUp?.call(fakes);
  container = ProviderContainer(overrides: fakes.overrides);
  addTearDown(container.dispose);
  container.listen(talkViewModelProvider(_id), (_, _) {});
  unawaited(vm().start());
  await flush(tester);
}

/// The user says [words]; the final result arrives.
Future<void> say(WidgetTester tester, String words) async {
  expect(talk().phase, TalkPhase.listening);
  fakes.input.partial(words);
  await flush(tester);
  fakes.input.finalResult(words);
  await flush(tester);
}

/// One full turn: say, reply in two sentences, both spoken, mic again.
Future<void> fullTurn(WidgetTester tester, String words) async {
  await say(tester, words);
  fakes.streams.delta(_first);
  fakes.streams.delta(_second);
  fakes.streams.done(reply: '$_first$_second');
  await flush(tester);
  fakes.output.finishSpeaking();
  await flush(tester);
  fakes.output.finishSpeaking();
  await flush(tester);
  await tester.pump(TalkViewModel.micGap);
  await flush(tester);
}

void main() {
  group('checking and listening', () {
    testWidgets('opens the mic after checking, without a tap (AC2)', (
      tester,
    ) async {
      await open(tester);
      expect(talk().phase, TalkPhase.listening);
      expect(fakes.input.listenCalls, 1);
      fakes.input.partial('plan a');
      await flush(tester);
      expect(talk().transcript, 'plan a');
    });

    testWidgets('a tap during checking does nothing (AC7)', (tester) async {
      final input = FakeSpeechInput()
        ..initializeGate = Completer<SpeechAvailability>();
      await open(tester, input: input);
      expect(talk().phase, TalkPhase.checking);
      vm().interrupt();
      await flush(tester);
      expect(talk().phase, TalkPhase.checking);
      input.initializeGate!.complete(SpeechAvailability.available);
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
      expect(input.listenCalls, 1);
    });
  });

  group('turns', () {
    testWidgets('a final transcript goes through ChatViewModel.send with a '
        'fresh clientMessageId per turn; stored like typed (AC3)', (
      tester,
    ) async {
      await open(tester);
      await fullTurn(tester, 'plan a weekend');
      await fullTurn(tester, 'and the next one');
      expect(fakes.remote.sent, ['plan a weekend', 'and the next one']);
      expect(fakes.remote.clientIds.toSet(), hasLength(2));
      expect(chat().messages.map((m) => m.content), [
        'plan a weekend',
        '$_first$_second',
        'and the next one',
        '$_first$_second',
      ]);
      expect(chat().pending, isEmpty);
    });

    testWidgets('sentences are spoken in order; the first starts before the '
        'stream ends (AC4)', (tester) async {
      await open(tester);
      await say(tester, 'tell me something');
      expect(talk().phase, TalkPhase.thinking);
      expect(talk().transcript, 'tell me something');
      fakes.streams.delta(_first);
      fakes.streams.delta(' And this');
      await flush(tester);
      expect(talk().phase, TalkPhase.speaking);
      // Spoken while the stream is still open.
      expect(fakes.output.spoken, [_first]);
      expect(vm().reply.value, '$_first And this');
      fakes.streams.delta(' is the second sentence, a bit longer.');
      fakes.streams.done(reply: '$_first$_second');
      await flush(tester);
      // The second waits for the first to finish.
      expect(fakes.output.spoken, [_first]);
      fakes.output.finishSpeaking();
      await flush(tester);
      expect(fakes.output.spoken, [_first, _second.trim()]);
      expect(vm().reply.value, '$_first$_second');
    });

    testWidgets('the mic opens again at least 1 s after the last sentence '
        '(AC5); never while speaking', (tester) async {
      await open(tester);
      await say(tester, 'tell me something');
      fakes.streams.delta('$_first$_second');
      fakes.streams.done(reply: '$_first$_second');
      await flush(tester);
      fakes.output.finishSpeaking();
      await flush(tester);
      expect(fakes.output.speaking, isTrue);
      expect(fakes.input.listenCalls, 1);
      fakes.output.finishSpeaking();
      await flush(tester);
      await tester.pump(TalkViewModel.micGap - const Duration(milliseconds: 1));
      expect(fakes.input.listenCalls, 1);
      expect(talk().phase, TalkPhase.speaking);
      await tester.pump(const Duration(milliseconds: 1));
      await flush(tester);
      expect(fakes.input.listenCalls, 2);
      expect(talk().phase, TalkPhase.listening);
    });

    testWidgets('at most 8 sentences wait; the rest only shows', (
      tester,
    ) async {
      await open(tester);
      await say(tester, 'a long answer please');
      final sentences = [
        for (var i = 0; i < 12; i++) 'Sentence number $i is long enough. ',
      ];
      fakes.streams.delta(sentences.join());
      fakes.streams.done(reply: sentences.join());
      await flush(tester);
      for (var i = 0; i < 12; i++) {
        fakes.output.finishSpeaking();
        await flush(tester);
      }
      // One speaking plus eight queued.
      expect(fakes.output.spoken, hasLength(9));
      expect(vm().reply.value, sentences.join());
    });
  });

  group('barge-in (AC7, AC8)', () {
    Future<void> speaking(WidgetTester tester) async {
      await open(tester);
      await say(tester, 'tell me something');
      fakes.streams.delta('$_first And this');
      await flush(tester);
      expect(talk().phase, TalkPhase.speaking);
      expect(fakes.output.speaking, isTrue);
    }

    testWidgets('a tap stops speech at once, clears the queue and listens; '
        'the stream finishes and is stored; the next send waits', (
      tester,
    ) async {
      await speaking(tester);
      final stops = fakes.output.stopCalls;
      vm().interrupt();
      // Synchronously: no frame, no await.
      expect(fakes.output.stopCalls, greaterThan(stops));
      expect(fakes.output.speaking, isFalse);
      expect(talk().phase, TalkPhase.listening);
      await flush(tester);
      expect(fakes.input.listenCalls, 2);
      // More reply text arrives: shown, never spoken.
      fakes.streams.delta(' is the second sentence, a bit longer. Third one.');
      await flush(tester);
      expect(fakes.output.spoken, [_first]);
      expect(vm().reply.value, contains('Third one.'));
      expect(fakes.remote.cancelledStreams, 0);
      // The next question waits for the reply to finish.
      await say(tester, 'next question please');
      expect(talk().phase, TalkPhase.finishing);
      expect(fakes.remote.sent, ['tell me something']);
      fakes.streams.done(reply: 'The full reply.', index: 0);
      await flush(tester);
      // The interrupted reply is stored in full, like any turn.
      expect(chat().messages.map((m) => m.content), [
        'tell me something',
        'The full reply.',
      ]);
      expect(fakes.remote.sent, ['tell me something', 'next question please']);
      expect(talk().phase, TalkPhase.thinking);
      expect(fakes.output.spoken, [_first]);
    });

    testWidgets('tap exactly as the last sentence ends: one mic open', (
      tester,
    ) async {
      await open(tester);
      await say(tester, 'tell me something');
      fakes.streams.delta(_first);
      fakes.streams.done(reply: _first);
      await flush(tester);
      fakes.output.finishSpeaking();
      vm().interrupt();
      await flush(tester);
      await tester.pump(const Duration(seconds: 2));
      await flush(tester);
      expect(fakes.input.listenCalls, 2);
      expect(talk().phase, TalkPhase.listening);
    });

    testWidgets('tap while speak() completes: nothing more is spoken', (
      tester,
    ) async {
      await speaking(tester);
      fakes.streams.delta(' is the second sentence, a bit longer. ');
      await flush(tester);
      vm().interrupt();
      fakes.output.finishSpeaking();
      await flush(tester);
      fakes.streams.done(reply: 'All of it.');
      await flush(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(fakes.output.spoken, [_first]);
    });

    testWidgets('tap twice: the second tap is ignored', (tester) async {
      await speaking(tester);
      vm().interrupt();
      vm().interrupt();
      await flush(tester);
      expect(fakes.input.listenCalls, 2);
    });

    testWidgets('tap while thinking: listens, the reply is not spoken', (
      tester,
    ) async {
      await open(tester);
      await say(tester, 'tell me something');
      expect(talk().phase, TalkPhase.thinking);
      vm().interrupt();
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
      fakes.streams.delta('$_first$_second');
      fakes.streams.done(reply: '$_first$_second');
      await flush(tester);
      expect(fakes.output.spoken, isEmpty);
      expect(talk().phase, TalkPhase.listening);
      expect(chat().messages, hasLength(2));
    });

    testWidgets('a failure after the tap stays in the chat, Talk listens on', (
      tester,
    ) async {
      await speaking(tester);
      vm().interrupt();
      await flush(tester);
      fakes.streams.fail(const NetworkException(message: 'Connection lost.'));
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
      expect(chat().pending.single.failed, isTrue);
      expect(fakes.output.spoken, [_first]);
    });

    testWidgets('no sentence after Stop; late callbacks after dispose are '
        'ignored', (tester) async {
      await speaking(tester);
      vm().stop();
      expect(talk().exit, TalkExit.stopped);
      expect(fakes.input.listening, isFalse);
      fakes.streams.delta(' is the second sentence, a bit longer. More. ');
      fakes.output.finishSpeaking();
      await flush(tester);
      expect(fakes.output.spoken, [_first]);
      // The view closes: the provider is disposed with work in flight.
      fakes.streams.delta('Even more text that is long enough. ');
      container.dispose();
      fakes.streams.done(reply: 'x');
      fakes.input.partial('late words');
      await flush(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(fakes.output.spoken, [_first]);
    });

    testWidgets('background ends the loop: mic and speech stop', (
      tester,
    ) async {
      await speaking(tester);
      final stops = fakes.output.stopCalls;
      vm().onLifecycleChanged(AppLifecycleState.paused);
      expect(talk().exit, TalkExit.background);
      expect(fakes.output.stopCalls, greaterThan(stops));
      fakes.streams.delta(' is the second sentence, a bit longer. ');
      fakes.output.finishSpeaking();
      await flush(tester);
      expect(fakes.output.spoken, [_first]);
    });

    testWidgets('inactive while listening ends the loop and cancels the mic '
        '(AC12)', (tester) async {
      await open(tester);
      final cancels = fakes.input.cancelCalls;
      vm().onLifecycleChanged(AppLifecycleState.inactive);
      expect(talk().exit, TalkExit.background);
      expect(fakes.input.cancelCalls, cancels + 1);
    });

    testWidgets('Stop while listening cancels the mic and TTS (AC12)', (
      tester,
    ) async {
      await open(tester);
      final stops = fakes.output.stopCalls;
      vm().stop();
      expect(talk().exit, TalkExit.stopped);
      expect(fakes.input.cancelCalls, 1);
      expect(fakes.output.stopCalls, stops + 1);
    });
  });

  group('loop limits (AC9)', () {
    testWidgets('empty, noise and 1-letter transcripts never reach the API; '
        'two empty results in a row end Talk', (tester) async {
      await open(tester);
      await say(tester, 'a');
      expect(talk().phase, TalkPhase.listening);
      expect(talk().transcript, isEmpty);
      await tester.pump(TalkViewModel.micGap);
      await flush(tester);
      fakes.input.error(SpeechErrorKind.noSpeech);
      await flush(tester);
      expect(talk().exit, TalkExit.silence);
      expect(fakes.remote.sent, isEmpty);
    });

    test('an utterance has 2 words or 3 letters', () {
      for (final noise in ['', '  ', 'a', 'hm', '.', '5', '?!', 'ok']) {
        expect(TalkViewModel.isUtterance(noise), isFalse, reason: noise);
      }
      for (final words in ['hey', 'go on', 'what time', 'été']) {
        expect(TalkViewModel.isUtterance(words), isTrue, reason: words);
      }
    });

    testWidgets('one empty result, then words: the count starts again', (
      tester,
    ) async {
      await open(tester);
      fakes.input.error(SpeechErrorKind.noSpeech);
      await flush(tester);
      expect(talk().exit, isNull);
      await tester.pump(TalkViewModel.micGap);
      await flush(tester);
      await fullTurn(tester, 'a real question');
      fakes.input.error(SpeechErrorKind.noSpeech);
      await flush(tester);
      expect(talk().exit, isNull);
    });

    testWidgets('an instant recognizer opens the mic at most once a second; '
        'the session ends after 20 turns', (tester) async {
      await open(
        tester,
        input: InstantSpeechInput('what is new today'),
        output: InstantSpeechOutput(),
        manualStreams: false,
      );
      for (var second = 1; second <= 5; second++) {
        await tester.pump(const Duration(seconds: 1));
        await flush(tester);
        expect(vm().micOpens, lessThanOrEqualTo(second + 1));
      }
      await tester.pump(const Duration(seconds: 30));
      await flush(tester);
      expect(talk().exit, TalkExit.turnCap);
      expect(fakes.remote.sent, hasLength(TalkViewModel.maxTurns));
    });
  });

  group('daily quota (AC10)', () {
    testWidgets('5 or fewer left shows the count; usage is refreshed after '
        'each turn', (tester) async {
      await open(tester, usage: chatUsage(47, 50));
      expect(talk().turnsLeft, 3);
      expect(talk().lowOnTurns, isTrue);
      final before = fakes.usage.refreshes;
      await fullTurn(tester, 'one question');
      expect(fakes.usage.refreshes, before + 1);
      fakes.usage.set(chatUsage(48, 50));
      await flush(tester);
      expect(talk().turnsLeft, 2);
    });

    testWidgets('6 left: no indicator', (tester) async {
      await open(tester, usage: chatUsage(44, 50));
      expect(talk().lowOnTurns, isFalse);
    });

    testWidgets('0 left: limit with the reset time, the mic never opens', (
      tester,
    ) async {
      final resets = DateTime.utc(2026, 12, 8);
      await open(tester, usage: chatUsage(50, 50, resetsAt: resets));
      expect(talk().phase, TalkPhase.limit);
      expect(talk().limitResetsAt, resets);
      expect(fakes.input.listenCalls, 0);
      expect(fakes.remote.sent, isEmpty);
    });

    testWidgets('used up during a turn: no next turn is sent', (tester) async {
      await open(tester, usage: chatUsage(49, 50));
      await say(tester, 'last question');
      fakes.usage.set(chatUsage(50, 50));
      fakes.streams.delta(_first);
      fakes.streams.done(reply: _first);
      await flush(tester);
      fakes.output.finishSpeaking();
      await flush(tester);
      await tester.pump(TalkViewModel.micGap);
      await flush(tester);
      expect(talk().phase, TalkPhase.limit);
      expect(fakes.input.listenCalls, 1);
    });

    testWidgets('DAILY_LIMIT_REACHED stops the loop with its reset time', (
      tester,
    ) async {
      final resets = DateTime.utc(2026, 12, 8, 0, 0);
      await open(tester);
      await say(tester, 'one more');
      fakes.streams.fail(
        ServerException(
          message: ApiErrorCodes.dailyLimitMessage,
          statusCode: 429,
          code: ApiErrorCodes.dailyLimitReached,
          limitKind: ApiErrorCodes.limitChat,
          resetsAt: resets,
          retryAfterSeconds: 3600,
        ),
      );
      await flush(tester);
      expect(talk().phase, TalkPhase.limit);
      expect(talk().limitResetsAt, resets);
      await tester.pump(const Duration(seconds: 5));
      expect(fakes.input.listenCalls, 1);
    });
  });

  group('errors (AC11)', () {
    for (final (name, error) in [
      ('offline', const NetworkException(message: 'You are offline.')),
      (
        'AI busy',
        const ServerException(
          message: 'AI is busy, try again in a moment',
          statusCode: 503,
          code: ApiErrorCodes.aiProviderBusy,
          retryAfterSeconds: 12,
        ),
      ),
      (
        'too many streams',
        const ServerException(
          message: ApiErrorCodes.tooManyStreamsMessage,
          statusCode: 429,
          code: ApiErrorCodes.tooManyStreams,
          retryAfterSeconds: 5,
        ),
      ),
    ]) {
      testWidgets('$name: stops the loop with one line and Retry; Retry '
          'resends the same clientMessageId, never auto-retried', (
        tester,
      ) async {
        await open(tester);
        await say(tester, 'what is new');
        fakes.streams.fail(error);
        await flush(tester);
        expect(talk().phase, TalkPhase.error);
        expect(talk().failure, error.message);
        expect(
          talk().retryAfterSeconds,
          error is ServerException ? error.retryAfterSeconds : null,
        );
        expect(fakes.input.listening, isFalse);
        await tester.pump(const Duration(seconds: 30));
        expect(fakes.remote.sent, hasLength(1));
        unawaited(vm().retry());
        await flush(tester);
        expect(talk().phase, TalkPhase.thinking);
        expect(fakes.remote.clientIds, hasLength(2));
        expect(fakes.remote.clientIds[1], fakes.remote.clientIds[0]);
        fakes.streams.done(reply: _first);
        await flush(tester);
        expect(chat().messages, hasLength(2));
        expect(chat().pending, isEmpty);
      });
    }

    testWidgets('Retry waits out the server\'s Retry-After (security LOW)', (
      tester,
    ) async {
      await open(tester);
      await say(tester, 'what is new');
      fakes.streams.fail(
        const ServerException(
          message: ApiErrorCodes.tooManyStreamsMessage,
          statusCode: 429,
          code: ApiErrorCodes.tooManyStreams,
          retryAfterSeconds: 5,
        ),
      );
      await flush(tester);
      await tester.pump(const Duration(seconds: 4));
      unawaited(vm().retry());
      await flush(tester);
      expect(talk().phase, TalkPhase.error);
      expect(fakes.remote.clientIds, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      unawaited(vm().retry());
      await flush(tester);
      expect(talk().phase, TalkPhase.thinking);
      expect(fakes.remote.clientIds, hasLength(2));
      fakes.streams.done(reply: _first);
      await flush(tester);
    });

    testWidgets('a stream cut after some text: error, the text stays', (
      tester,
    ) async {
      await open(tester);
      await say(tester, 'what is new');
      fakes.streams.delta(_first);
      await flush(tester);
      fakes.streams.fail(
        const NetworkException(message: 'The reply was interrupted.'),
      );
      await flush(tester);
      expect(talk().phase, TalkPhase.error);
      expect(vm().reply.value, _first);
      expect(fakes.output.speaking, isFalse);
    });

    testWidgets('a recognizer error: error view; Retry listens again', (
      tester,
    ) async {
      await open(tester);
      fakes.input.error(SpeechErrorKind.networkRequired);
      await flush(tester);
      expect(talk().phase, TalkPhase.error);
      expect(talk().problem, TalkProblem.networkRequired);
      unawaited(vm().retry());
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
      expect(fakes.input.listenCalls, 2);
    });
  });

  group('fallbacks (AC13)', () {
    testWidgets('permission not granted: rationale; Not now leaves', (
      tester,
    ) async {
      await open(
        tester,
        setUp: (f) => f.input.permissionStatus = SpeechPermission.denied,
      );
      expect(talk().phase, TalkPhase.rationale);
      await vm().onRationaleResult(accepted: false);
      expect(talk().exit, TalkExit.notNow);
      expect(fakes.input.initializeCalls, 0);
    });

    testWidgets('rationale Continue asks the OS, then listens', (tester) async {
      await open(
        tester,
        setUp: (f) => f.input.permissionStatus = SpeechPermission.denied,
      );
      unawaited(vm().onRationaleResult(accepted: true));
      await flush(tester);
      expect(fakes.input.initializeCalls, 1);
      expect(talk().phase, TalkPhase.listening);
    });

    testWidgets('refused at the OS prompt: permission view, Try again', (
      tester,
    ) async {
      await open(
        tester,
        setUp: (f) {
          f.input.permissionStatus = SpeechPermission.denied;
          f.input.availability = SpeechAvailability.permissionDenied;
        },
      );
      unawaited(vm().onRationaleResult(accepted: true));
      await flush(tester);
      expect(talk().phase, TalkPhase.permission);
      expect(talk().permanentlyDenied, isFalse);
      fakes.input.availability = SpeechAvailability.available;
      unawaited(vm().requestPermissionAgain());
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
    });

    testWidgets('permanently denied: Settings; back from Settings re-checks', (
      tester,
    ) async {
      await open(
        tester,
        setUp: (f) =>
            f.input.permissionStatus = SpeechPermission.permanentlyDenied,
      );
      expect(talk().phase, TalkPhase.permission);
      expect(talk().permanentlyDenied, isTrue);
      await vm().openSettings();
      expect(fakes.voice.settings.opens, 1);
      // Leaving for Settings does not end the view.
      vm().onLifecycleChanged(AppLifecycleState.paused);
      expect(talk().exit, isNull);
      fakes.input.permissionStatus = SpeechPermission.granted;
      vm().onLifecycleChanged(AppLifecycleState.resumed);
      await flush(tester);
      expect(talk().phase, TalkPhase.listening);
    });

    testWidgets('no recognizer: unavailable', (tester) async {
      await open(
        tester,
        setUp: (f) => f.input.availability = SpeechAvailability.unavailable,
      );
      expect(talk().phase, TalkPhase.unavailable);
      expect(talk().unavailable, TalkUnavailable.recognizer);
      vm().typeInstead();
      expect(talk().exit, TalkExit.typeInstead);
    });

    testWidgets('no speech engine: unavailable before any mic', (tester) async {
      await open(tester, setUp: (f) => f.output.available = false);
      expect(talk().phase, TalkPhase.unavailable);
      expect(talk().unavailable, TalkUnavailable.speechEngine);
      expect(fakes.input.permissionCalls, 0);
    });
  });

  testWidgets('an image request leaves Talk; the chat shows it', (
    tester,
  ) async {
    await open(tester);
    await say(tester, 'draw a lighthouse');
    fakes.streams.last.add(const ChatStreamImagePending());
    await flush(tester);
    expect(talk().exit, TalkExit.image);
  });

  test('toString holds no words', () {
    const state = TalkState(
      phase: TalkPhase.listening,
      transcript: 'SENTINEL-WORDS',
    );
    expect(state.toString(), isNot(contains('SENTINEL')));
  });
}
