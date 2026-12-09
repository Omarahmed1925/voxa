import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/data/voice/shared_prefs_tts_preference_store.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/tts_preference_view_model.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';

import '../../helpers/chat_fakes.dart';
import '../../helpers/image_fakes.dart';
import '../../helpers/voice_fakes.dart';

void main() {
  late FakeChatRemoteDataSource remote;
  late VoiceFakes voice;
  late ProviderContainer container;
  late ProviderSubscription<VoiceState> keepAlive;
  final chatProvider = chatViewModelProvider('c1');
  final provider = voiceViewModelProvider('c1');

  Future<void> load({int messages = 0}) async {
    remote = FakeChatRemoteDataSource(sampleMessages(messages));
    voice = VoiceFakes();
    container = ProviderContainer(
      overrides: [
        chatRemoteDataSourceProvider.overrideWithValue(remote),
        ...voice.overrides,
      ],
    );
    addTearDown(container.dispose);
    keepAlive = container.listen(provider, (_, _) {});
    await container.read(chatProvider.future);
    await container.read(ttsPreferenceProvider.future);
  }

  VoiceViewModel vm() => container.read(provider.notifier);
  VoiceState state() => container.read(provider);
  ChatState chat() => container.read(chatProvider).requireValue;

  /// Lets queued microtasks and stream events run.
  Future<void> flush() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> startListening() async {
    await vm().onMicTap();
    await flush();
    expect(state().phase, VoicePhase.listening);
  }

  group('permission and start', () {
    test('never asked: rationale first, Continue asks and listens', () async {
      await load();
      voice.input.permissionStatus = SpeechPermission.denied;
      await vm().onMicTap();
      expect(state().phase, VoicePhase.rationale);
      expect(voice.input.initializeCalls, 0, reason: 'no OS prompt yet');

      await vm().onRationaleResult(accepted: true);
      await flush();
      expect(voice.input.initializeCalls, 1);
      expect(state().phase, VoicePhase.listening);
      expect(voice.input.listenCalls, 1);
    });

    test('Not now: back to idle, no OS prompt', () async {
      await load();
      voice.input.permissionStatus = SpeechPermission.denied;
      await vm().onMicTap();
      await vm().onRationaleResult(accepted: false);
      expect(state().phase, VoicePhase.idle);
      expect(voice.input.initializeCalls, 0);
      expect(voice.input.listenCalls, 0);
    });

    test('already granted: no rationale, straight to listening', () async {
      await load();
      await startListening();
      expect(voice.input.initializeCalls, 1);
    });

    test('requesting while the OS prompt is up; taps are ignored', () async {
      await load();
      voice.input.permissionStatus = SpeechPermission.denied;
      voice.input.initializeGate = Completer();
      await vm().onMicTap();
      final answering = vm().onRationaleResult(accepted: true);
      await flush();
      expect(state().phase, VoicePhase.requestingPermission);
      await vm().onMicTap();
      expect(voice.input.permissionCalls, 1);
      voice.input.initializeGate!.complete(SpeechAvailability.available);
      await answering;
      await flush();
      expect(state().phase, VoicePhase.listening);
    });

    test('denied: notice, and the mic can ask again next time', () async {
      await load();
      voice.input
        ..permissionStatus = SpeechPermission.denied
        ..availability = SpeechAvailability.permissionDenied;
      await vm().onMicTap();
      await vm().onRationaleResult(accepted: true);
      expect(state().phase, VoicePhase.idle);
      expect(state().notice, VoiceNotice.permissionDenied);
      final seq = state().noticeSeq;

      await vm().onMicTap();
      expect(state().phase, VoicePhase.rationale, reason: 'rationale again');
      expect(state().noticeSeq, seq);
    });

    test(
      'permanently denied on request: Settings notice, then direct',
      () async {
        await load();
        voice.input
          ..permissionStatus = SpeechPermission.denied
          ..availability = SpeechAvailability.permissionPermanentlyDenied;
        await vm().onMicTap();
        await vm().onRationaleResult(accepted: true);
        expect(state().notice, VoiceNotice.permanentlyDenied);

        // Next tap: no rationale and no prompt, the Settings notice again.
        await vm().onMicTap();
        expect(state().phase, VoicePhase.idle);
        expect(state().noticeSeq, 2);
        expect(voice.input.initializeCalls, 1);

        await vm().openSettings();
        expect(voice.settings.opens, 1);

        // Back from Settings: the permission is checked again.
        vm().onLifecycleChanged(AppLifecycleState.resumed);
        voice.input
          ..permissionStatus = SpeechPermission.granted
          ..availability = SpeechAvailability.available;
        await startListening();
      },
    );

    test(
      'permanently denied by status (iOS): Settings notice at once',
      () async {
        await load();
        voice.input.permissionStatus = SpeechPermission.permanentlyDenied;
        await vm().onMicTap();
        expect(state().phase, VoicePhase.idle);
        expect(state().notice, VoiceNotice.permanentlyDenied);
        expect(voice.input.initializeCalls, 0);
      },
    );

    test('unavailable recognizer: notice, mic stays unavailable', () async {
      await load();
      voice.input.availability = SpeechAvailability.unavailable;
      await vm().onMicTap();
      expect(state().unavailable, isTrue);
      expect(state().notice, VoiceNotice.unavailable);
      await vm().onMicTap();
      expect(state().noticeSeq, 2, reason: 'a tap explains again');
      expect(voice.input.initializeCalls, 1);
      expect(voice.input.listenCalls, 0);
    });
  });

  group('listening and sending', () {
    test('partials live; a final result sends once via the chat', () async {
      await load();
      await startListening();
      voice.input.partial('What is');
      await flush();
      expect(state().transcript, 'What is');
      voice.input.partial('What is the weather');
      await flush();
      expect(state().transcript, 'What is the weather');

      voice.input.finalResult('What is the weather today');
      await flush();
      expect(remote.sent, ['What is the weather today']);
      expect(
        chat().messages.last.content,
        'Reply to What is the weather today',
      );
      expect(state().transcript, isEmpty);
      expect(voice.input.cancelCalls, 1, reason: 'recognizer released');
    });

    test('tap while listening stops and sends the final words', () async {
      await load();
      await startListening();
      voice.input.partial('Hello Voxa');
      await flush();
      await vm().onMicTap();
      await flush();
      expect(voice.input.stopCalls, 1);
      expect(remote.sent, ['Hello Voxa']);
      expect(state().phase, isNot(VoicePhase.listening));
    });

    testWidgets('finalizing: taps ignored; last partial used on timeout', (
      tester,
    ) async {
      await load();
      voice.input.finalOnStop = false;
      await vm().onMicTap();
      await tester.pump();
      voice.input.partial('Remind me');
      await tester.pump();
      await vm().onMicTap();
      expect(state().phase, VoicePhase.finalizing);
      await vm().onMicTap();
      expect(voice.input.stopCalls, 1, reason: 'tap while finalizing');

      await tester.pump(VoiceViewModel.finalizeTimeout);
      await tester.pump();
      expect(remote.sent, ['Remind me']);
      await tester.pump(const Duration(seconds: 1));
    });

    test('mic closes by itself (pause): finalizing, then the final', () async {
      await load();
      await startListening();
      voice.input
        ..partial('Hi')
        ..stopped();
      await flush();
      expect(state().phase, VoicePhase.finalizing);
      voice.input
        ..finalResult('Hi there')
        ..end();
      await flush();
      expect(remote.sent, ['Hi there']);
    });

    test('ended without a final result sends the last partial', () async {
      await load();
      await startListening();
      voice.input
        ..partial('Just this')
        ..end();
      await flush();
      expect(remote.sent, ['Just this']);
    });

    test('blank final: no send, "no speech" notice, idle', () async {
      await load();
      await startListening();
      voice.input.finalResult('   ');
      await flush();
      expect(remote.sent, isEmpty);
      expect(state().phase, VoicePhase.idle);
      expect(state().notice, VoiceNotice.noSpeech);
    });

    for (final (kind, notice) in [
      (SpeechErrorKind.noSpeech, VoiceNotice.noSpeech),
      (SpeechErrorKind.networkRequired, VoiceNotice.networkRequired),
      (SpeechErrorKind.unavailable, VoiceNotice.unavailable),
      (SpeechErrorKind.other, VoiceNotice.failed),
    ]) {
      test('error $kind: idle with its notice, mic usable again', () async {
        await load();
        await startListening();
        voice.input.error(kind);
        await flush();
        expect(state().phase, VoicePhase.idle);
        expect(state().notice, notice);
        expect(voice.input.cancelCalls, 1);
        expect(remote.sent, isEmpty);
        await startListening();
      });
    }

    group('the recognizer is released on every end path', () {
      Future<void> endsWith(void Function() end) async {
        await load();
        await startListening();
        voice.input.partial('Some words');
        await flush();
        end();
        await flush();
        expect(voice.input.cancelCalls, 1);
        expect(voice.input.listening, isFalse, reason: 'mic left open');
        expect(state().capturing, isFalse);
      }

      test('final result', () => endsWith(() => voice.input.finalResult('x')));
      test('ended (done)', () => endsWith(() => voice.input.end()));
      test('no-match / speech timeout', () {
        return endsWith(() => voice.input.error(SpeechErrorKind.noSpeech));
      });
      test('error', () {
        return endsWith(() => voice.input.error(SpeechErrorKind.other));
      });
      test('blank final', () => endsWith(() => voice.input.finalResult(' ')));

      testWidgets('finalize timeout (plugin never answers)', (tester) async {
        await load();
        voice.input.finalOnStop = false;
        await vm().onMicTap();
        await tester.pump();
        voice.input.partial('Remind me');
        await tester.pump();
        await vm().onMicTap();
        await tester.pump(VoiceViewModel.finalizeTimeout);
        await tester.pump();
        expect(voice.input.cancelCalls, 1);
        expect(voice.input.listening, isFalse);
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('max listening time', (tester) async {
        await load();
        voice.input.finalOnStop = false;
        await vm().onMicTap();
        await tester.pump();
        await tester.pump(VoiceViewModel.maxListening);
        expect(voice.input.stopCalls, 1);
        await tester.pump(VoiceViewModel.finalizeTimeout);
        await tester.pump();
        expect(voice.input.cancelCalls, 1);
        expect(voice.input.listening, isFalse);
        expect(state().phase, VoicePhase.idle);
      });
    });

    test('no-speech timeout after some words keeps the words', () async {
      await load();
      await startListening();
      voice.input
        ..partial('Call mom')
        ..error(SpeechErrorKind.noSpeech);
      await flush();
      expect(remote.sent, ['Call mom']);
    });

    test('over 4000 characters: not sent, goes to the composer', () async {
      await load();
      await startListening();
      final long = 'word ' * 900;
      voice.input.finalResult(long);
      await flush();
      expect(remote.sent, isEmpty);
      expect(state().notice, VoiceNotice.tooLong);
      expect(state().draft, long.trim());
      expect(state().draft!.runes.length, greaterThan(MessageRules.maxLength));
    });

    test('mic disabled while a reply is pending', () async {
      await load();
      final gate = Completer<ChatExchange>();
      remote.onSend = (_) => gate.future;
      unawaited(container.read(chatProvider.notifier).send('Typed'));
      await flush();
      await vm().onMicTap();
      expect(voice.input.permissionCalls, 0);
      expect(state().phase, VoicePhase.idle);
      gate.complete(remote.exchange('Typed'));
      await flush();
    });

    test('the transcript never appears in toString', () async {
      await load();
      await startListening();
      voice.input.partial('SECRET-WORDS');
      await flush();
      expect(state().toString(), isNot(contains('SECRET-WORDS')));
      expect(
        const SpeechPartial('SECRET-WORDS').toString(),
        isNot(contains('SECRET')),
      );
      expect(
        const SpeechFinal('SECRET-WORDS').toString(),
        isNot(contains('SECRET')),
      );
    });
  });

  group('spoken replies', () {
    test('a voiced send: the reply is spoken once, then idle', () async {
      await load();
      await startListening();
      voice.input.finalResult('Tell me a joke');
      await flush();
      expect(voice.output.spoken, ['Reply to Tell me a joke']);
      expect(state().phase, VoicePhase.speaking);
      voice.output.finishSpeaking();
      await flush();
      expect(state().phase, VoicePhase.idle);
      expect(voice.output.spoken, hasLength(1));
    });

    test('an image reply is never read aloud (spec 007 AC23)', () async {
      await load();
      remote.onStream = (content, _) => imageTurn(content);
      await startListening();
      voice.input.finalResult('Draw a fox');
      await flush();
      expect(chat().messages.last.isImage, isTrue);
      expect(voice.output.spoken, isEmpty);
      expect(state().phase, VoicePhase.idle);
    });

    test('a typed send is read aloud too', () async {
      await load();
      await container.read(chatProvider.notifier).send('Typed question');
      await flush();
      expect(voice.output.spoken, ['Reply to Typed question']);
    });

    test('history on open and older pages are never spoken', () async {
      await load(messages: 70);
      await container.read(chatProvider.notifier).loadOlder();
      await flush();
      expect(chat().messages.length, greaterThan(30));
      expect(voice.output.spoken, isEmpty);
    });

    test('a failed send speaks nothing; its Retry reply is spoken', () async {
      await load();
      remote.onSend = (_) async =>
          throw const NetworkException(message: 'offline');
      await container.read(chatProvider.notifier).send('Hello');
      await flush();
      expect(voice.output.spoken, isEmpty);
      remote.onSend = null;
      final failed = chat().pending.single.localId;
      await container.read(chatProvider.notifier).retrySend(failed);
      await flush();
      expect(voice.output.spoken, ['Reply to Hello']);
    });

    test('streamed: deltas are never spoken; the stored reply is, once, '
        'after done', () async {
      await load();
      final wire = StreamController<ChatStreamEvent>();
      remote.onStream = (_, _) => wire.stream;
      final sending = container.read(chatProvider.notifier).send('Hi');
      await flush();
      for (var i = 0; i < 50; i++) {
        wire.add(ChatStreamDelta('w$i '));
      }
      await flush();
      expect(voice.output.spoken, isEmpty);
      wire.add(ChatStreamDone(remote.exchange('Hi')));
      await sending;
      await flush();
      expect(voice.output.spoken, ['Reply to Hi']);
    });

    test('streamed: an error after deltas speaks nothing', () async {
      await load();
      final wire = StreamController<ChatStreamEvent>();
      remote.onStream = (_, _) => wire.stream;
      final sending = container.read(chatProvider.notifier).send('Hi');
      await flush();
      wire
        ..add(const ChatStreamDelta('Partial'))
        ..add(const ChatStreamFailed(NetworkException(message: 'cut')));
      await sending;
      await flush();
      expect(voice.output.spoken, isEmpty);
    });

    test('a new send stops the reply being read aloud', () async {
      await load();
      await container.read(chatProvider.notifier).send('First');
      await flush();
      expect(state().phase, VoicePhase.speaking);
      final stops = voice.output.stopCalls;
      await container.read(chatProvider.notifier).send('Second');
      await flush();
      expect(voice.output.stopCalls, greaterThan(stops));
      expect(voice.output.spoken, ['Reply to First', 'Reply to Second']);
    });

    test('TTS off: nothing is spoken', () async {
      await load();
      await container.read(ttsPreferenceProvider.notifier).setEnabled(false);
      await container.read(chatProvider.notifier).send('Quiet please');
      await flush();
      expect(voice.output.spoken, isEmpty);
      expect(voice.preference.value, isFalse);
    });

    test('Markdown markers are not read out', () async {
      await load();
      remote.onSend = (c) async {
        final e = remote.exchange(c);
        return ChatExchange(
          userMessage: e.userMessage,
          assistantMessage: Message(
            id: e.assistantMessage.id,
            role: MessageRole.assistant,
            content: '**Bold** and `code`',
            createdAt: e.assistantMessage.createdAt,
          ),
          conversation: e.conversation,
        );
      };
      await container.read(chatProvider.notifier).send('Format');
      await flush();
      expect(voice.output.spoken, ['Bold and code']);
    });
  });

  group('stop rules', () {
    Future<void> speakReply() async {
      await container.read(chatProvider.notifier).send('Question');
      await flush();
      expect(state().phase, VoicePhase.speaking);
    }

    test('mic tap while speaking stops speech and starts listening', () async {
      await load();
      await speakReply();
      final stops = voice.output.stopCalls;
      await vm().onMicTap();
      await flush();
      expect(voice.output.stopCalls, greaterThan(stops));
      expect(voice.output.speaking, isFalse);
      expect(state().phase, VoicePhase.listening);
    });

    test('double tap while speaking starts one session only', () async {
      await load();
      await speakReply();
      voice.output.stopGate = Completer();
      final first = vm().onMicTap();
      expect(state().phase, VoicePhase.requestingPermission);
      final second = vm().onMicTap();
      voice.output.stopGate!.complete();
      await Future.wait([first, second]);
      await flush();
      expect(voice.input.permissionCalls, 1);
      expect(voice.input.initializeCalls, 1);
      expect(voice.input.listenCalls, 1);
      expect(state().phase, VoicePhase.listening);
    });

    test('double tap when idle starts one session only', () async {
      await load();
      final first = vm().onMicTap();
      final second = vm().onMicTap();
      await Future.wait([first, second]);
      await flush();
      expect(voice.input.permissionCalls, 1);
      expect(voice.input.listenCalls, 1);
    });

    test('listening always stops speech first', () async {
      await load();
      await startListening();
      expect(voice.output.stopCalls, 1);
    });

    test('toggle off stops speech now', () async {
      await load();
      await speakReply();
      await container.read(ttsPreferenceProvider.notifier).setEnabled(false);
      await flush();
      expect(voice.output.speaking, isFalse);
      expect(state().phase, VoicePhase.idle);
    });

    test('Stop (panel) stops speech without turning TTS off', () async {
      await load();
      await speakReply();
      await vm().stopSpeaking();
      expect(voice.output.speaking, isFalse);
      expect(container.read(ttsPreferenceProvider).value, isTrue);
    });

    for (final lifecycle in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      test('$lifecycle: speech stopped, listening cancelled', () async {
        await load();
        await speakReply();
        vm().onLifecycleChanged(lifecycle);
        await flush();
        expect(voice.output.speaking, isFalse);

        vm().onLifecycleChanged(AppLifecycleState.resumed);
        await startListening();
        voice.input.partial('half a sen');
        vm().onLifecycleChanged(lifecycle);
        await flush();
        expect(voice.input.cancelCalls, 1);
        expect(state().phase, VoicePhase.idle);
        expect(state().transcript, isEmpty);
        expect(remote.sent, ['Question'], reason: 'nothing sent');
      });
    }

    test('in the background a reply is not spoken', () async {
      await load();
      vm().onLifecycleChanged(AppLifecycleState.paused);
      await container.read(chatProvider.notifier).send('While away');
      await flush();
      expect(voice.output.spoken, isEmpty);
    });

    test('leaving the screen: speech stopped, listening cancelled', () async {
      await load();
      await startListening();
      // The screen stops listening on pop: the view model is disposed.
      keepAlive.close();
      await flush();
      expect(voice.input.cancelCalls, 1);
      expect(voice.output.stopCalls, greaterThanOrEqualTo(2));
    });
  });

  group('read-aloud preference', () {
    test('default on', () async {
      await load();
      expect(container.read(ttsPreferenceProvider).value, isTrue);
    });

    test('persists across a restart (shared preferences)', () async {
      SharedPreferences.setMockInitialValues({});
      final first = ProviderContainer(
        overrides: [
          ttsPreferenceStoreProvider.overrideWithValue(
            const SharedPrefsTtsPreferenceStore(),
          ),
        ],
      );
      expect(await first.read(ttsPreferenceProvider.future), isTrue);
      await first.read(ttsPreferenceProvider.notifier).setEnabled(false);
      first.dispose();
      // A restart: the cached instance is gone, values reload from storage.
      SharedPreferences.resetStatic();

      final second = ProviderContainer();
      addTearDown(second.dispose);
      expect(await second.read(ttsPreferenceProvider.future), isFalse);
    });
  });
}
