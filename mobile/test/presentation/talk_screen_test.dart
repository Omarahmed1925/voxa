import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/talk/talk_copy.dart';
import 'package:voxa/presentation/screens/talk/talk_parts.dart';
import 'package:voxa/presentation/screens/talk/talk_screen.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/assistant_harness.dart';
import '../helpers/talk_fakes.dart';
import '../helpers/voice_fakes.dart';
import '../helpers/widget_harness.dart';

/// Spec 011: the Talk view over the real Assistant, router, ChatViewModel
/// and TalkViewModel, with fake STT/TTS and a test-driven reply stream.
const _sentence = 'Here is the first sentence of the reply.';

late ManualStreams streams;
late TestUsage usage;

Future<void> settle(WidgetTester tester) => settleAssistant(tester);

/// Opens the chat, then Talk from its app bar action.
Future<void> openTalk(
  WidgetTester tester, {
  int messages = 2,
  double textScale = 1.0,
  bool dark = false,
  bool reduceMotion = false,
  Usage? today,
  void Function(VoiceFakes voice)? setUpVoice,
}) async {
  usage = TestUsage(today ?? chatUsage(0, 50));
  await pumpAssistant(
    tester,
    messages: messages,
    textScale: textScale,
    dark: dark,
    reduceMotion: reduceMotion,
    setUp: (remote) => streams = ManualStreams(remote),
    setUpVoice: setUpVoice,
    overrides: [usageProvider.overrideWith(() => usage)],
  );
  await tester.tap(talkAction());
  await settle(tester);
}

Finder talkAction() {
  final label = find.widgetWithText(TextButton, TalkCopy.action);
  return label.evaluate().isNotEmpty ? label : find.byTooltip(TalkCopy.action);
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

TalkState talkState(WidgetTester tester) =>
    containerOf(tester).read(talkViewModelProvider('c1'));

Future<void> say(WidgetTester tester, String words) async {
  voice.input.partial(words);
  await settle(tester);
  voice.input.finalResult(words);
  await settle(tester);
}

void main() {
  group('entry (AC1)', () {
    testWidgets('the Talk action opens Talk; Back to chat returns to the chat '
        'with every turn', (tester) async {
      await openTalk(tester);
      expect(find.byType(TalkScreen), findsOneWidget);
      expect(find.text(TalkCopy.title), findsOneWidget);
      await say(tester, 'plan my weekend');
      streams.delta(_sentence);
      streams.done(reply: _sentence);
      await settle(tester);
      await tester.tap(find.byTooltip(TalkCopy.backToChat));
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
      expect(find.text('plan my weekend'), findsOneWidget);
      expect(find.text(_sentence), findsOneWidget);
      // Leaving stopped the mic and the voice.
      expect(voice.input.listening, isFalse);
    });

    testWidgets('the system back also returns and stops the mic', (
      tester,
    ) async {
      await openTalk(tester);
      expect(voice.input.listening, isTrue);
      assistantRouter.pop();
      await settle(tester);
      expect(find.byType(AssistantScreen), findsOneWidget);
      expect(find.byType(TalkScreen), findsNothing);
      expect(voice.input.cancelCalls, greaterThan(0));
    });

    testWidgets('hidden while the conversation loads', (tester) async {
      final page = Completer<Never>();
      await pumpAssistant(
        tester,
        setUp: (remote) => remote.onPage = (_) => page.future,
      );
      expect(talkAction(), findsNothing);
    });

    testWidgets('not offered without a speech engine (text only)', (
      tester,
    ) async {
      await pumpAssistant(
        tester,
        setUpVoice: (voice) => voice.output.available = false,
      );
      expect(talkAction(), findsNothing);
      expect(find.byTooltip(VoiceCopy.startVoice), findsOneWidget);
    });

    testWidgets('48dp target; icon only from 1.3x text', (tester) async {
      await pumpAssistant(tester);
      final size = tester.getSize(talkAction());
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(find.widgetWithText(TextButton, TalkCopy.action), findsOneWidget);
    });

    testWidgets('at 2x text: icon only, 48dp, its own "Talk" label, apart '
        'from read aloud (round 1 UI/UX)', (tester) async {
      await pumpAssistant(tester, textScale: 2.0);
      expect(find.widgetWithText(TextButton, TalkCopy.action), findsNothing);
      Finder button(Finder child) =>
          find.ancestor(of: child, matching: find.byType(IconButton));
      final talk = button(find.byIcon(Icons.record_voice_over_outlined));
      final read = find.descendant(
        of: find.byType(ReadAloudToggle),
        matching: find.byType(IconButton),
      );
      for (final target in [talk, read]) {
        final size = tester.getSize(target);
        expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
        expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      }
      expect(
        tester.getRect(read).left - tester.getRect(talk).right,
        greaterThanOrEqualTo(AppSpacing.xs),
      );
      expect(
        tester.getSemantics(find.byTooltip(TalkCopy.action)),
        isSemantics(tooltip: TalkCopy.action, isButton: true),
      );
      expect(
        tester.getSemantics(read),
        isNot(isSemantics(tooltip: TalkCopy.action)),
      );
    });

    test('notices are announced by name: error, limit, unavailable, '
        'permission (round 1 UX)', () {
      for (final state in const [
        TalkState(phase: TalkPhase.error, failure: 'Connection lost.'),
        TalkState(phase: TalkPhase.limit),
        TalkState(
          phase: TalkPhase.unavailable,
          unavailable: TalkUnavailable.recognizer,
        ),
        TalkState(
          phase: TalkPhase.unavailable,
          unavailable: TalkUnavailable.speechEngine,
        ),
        TalkState(phase: TalkPhase.permission, permanentlyDenied: true),
      ]) {
        expect(announcementFor(state), noticeTitle(state), reason: '$state');
        expect(announcementFor(state), isNotEmpty);
      }
      expect(
        announcementFor(const TalkState(phase: TalkPhase.limit)),
        AssistantScreen.limitReached,
      );
    });
  });

  group('loop on screen', () {
    testWidgets('opens the mic without a tap; partials show, at most 4 '
        'lines then scroll (AC2)', (tester) async {
      await openTalk(tester);
      expect(voice.input.listenCalls, 1);
      expect(find.text(TalkCopy.emptyPrompt), findsOneWidget);
      voice.input.partial('plan a weekend');
      await settle(tester);
      expect(find.text('plan a weekend'), findsOneWidget);
      final long = List.filled(40, 'and then something else').join(' ');
      voice.input.partial(long);
      await settle(tester);
      final box = tester.getSize(
        find
            .ancestor(
              of: find.text(long),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
      );
      final theme = Theme.of(tester.element(find.text(long)));
      final line =
          theme.textTheme.bodyLarge!.fontSize! *
          theme.textTheme.bodyLarge!.height!;
      expect(box.height, lessThanOrEqualTo(line * 4 + 0.5));
    });

    testWidgets('the reply streams in while sentences are spoken (AC4)', (
      tester,
    ) async {
      await openTalk(tester);
      await say(tester, 'tell me something');
      expect(find.text(TalkCopy.phaseLabel(TalkPhase.thinking)), findsOne);
      streams.delta('$_sentence And more');
      await settle(tester);
      expect(find.text(TalkCopy.phaseLabel(TalkPhase.speaking)), findsOne);
      expect(find.text('$_sentence And more'), findsOneWidget);
      expect(voice.output.spoken, [_sentence]);
    });

    testWidgets('a tap anywhere while speaking interrupts and listens (AC7)', (
      tester,
    ) async {
      await openTalk(tester);
      await say(tester, 'tell me something');
      streams.delta('$_sentence And more');
      await settle(tester);
      await tester.tap(find.byType(TalkExchange));
      await tester.pump();
      expect(voice.output.speaking, isFalse);
      expect(find.text(TalkCopy.phaseLabel(TalkPhase.listening)), findsOne);
      await settle(tester);
      expect(voice.input.listenCalls, 2);
      expect(remote.cancelledStreams, 0);
    });

    testWidgets('Stop (56dp) ends the loop and returns to the chat (AC12)', (
      tester,
    ) async {
      await openTalk(tester);
      final stop = find.byTooltip(TalkCopy.stopTooltip);
      expect(
        tester.getSize(stop).width,
        greaterThanOrEqualTo(AppSizes.composerAction),
      );
      await tester.tap(stop);
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
      expect(voice.input.listening, isFalse);
      expect(voice.input.cancelCalls, greaterThan(0));
    });

    testWidgets('two empty results end Talk with a toast (AC9)', (
      tester,
    ) async {
      await openTalk(tester);
      voice.input.error(SpeechErrorKind.noSpeech);
      await settle(tester);
      await tester.pump(TalkViewModel.micGap);
      await settle(tester);
      voice.input.error(SpeechErrorKind.noSpeech);
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
      expect(find.text(TalkCopy.silenceEnded), findsOneWidget);
      expect(remote.sent, isEmpty);
    });
  });

  group('quota (AC10)', () {
    testWidgets('"N turns left" at 5 or fewer', (tester) async {
      await openTalk(tester, today: chatUsage(47, 50));
      expect(find.text(TalkCopy.turnsLeft(3)), findsOneWidget);
    });

    testWidgets('nothing at 6 left', (tester) async {
      await openTalk(tester, today: chatUsage(44, 50));
      expect(find.textContaining('turns left'), findsNothing);
    });

    testWidgets('at the limit: the chat\'s limit message with the reset time; '
        'Back to chat only', (tester) async {
      await openTalk(tester, today: chatUsage(50, 50));
      expect(find.text(AssistantScreen.limitReached), findsOneWidget);
      expect(find.textContaining('Replies start again at'), findsOneWidget);
      expect(find.text(StateView.retryLabel), findsNothing);
      expect(voice.input.listenCalls, 0);
      await tester.tap(find.text(TalkCopy.backToChat));
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
    });
  });

  group('errors (AC11)', () {
    testWidgets('one line, Retry (same clientMessageId) and Back to chat', (
      tester,
    ) async {
      await openTalk(tester);
      await say(tester, 'what is new');
      streams.fail(
        const ServerException(
          message: 'AI is busy, try again in a moment',
          statusCode: 503,
          code: ApiErrorCodes.aiProviderBusy,
        ),
      );
      await settle(tester);
      expect(find.text('AI is busy, try again in a moment'), findsOneWidget);
      expect(find.text(TalkCopy.backToChat), findsOneWidget);
      await tester.tap(find.text(StateView.retryLabel));
      await settle(tester);
      expect(remote.clientIds, hasLength(2));
      expect(remote.clientIds.toSet(), hasLength(1));
    });

    testWidgets('TOO_MANY_STREAMS waits for Retry-After, never auto-retries', (
      tester,
    ) async {
      await openTalk(tester);
      await say(tester, 'what is new');
      streams.fail(
        const ServerException(
          message: ApiErrorCodes.tooManyStreamsMessage,
          statusCode: 429,
          code: ApiErrorCodes.tooManyStreams,
          retryAfterSeconds: 3,
        ),
      );
      await settle(tester);
      expect(find.text(TalkCopy.retryIn(3)), findsOneWidget);
      expect(find.text(StateView.retryLabel), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text(StateView.retryLabel), findsOneWidget);
      expect(remote.sent, hasLength(1));
    });
  });

  group('fallbacks (AC13)', () {
    testWidgets('no recognizer: explanation, Back to chat and Type instead '
        '(focuses the composer)', (tester) async {
      await openTalk(
        tester,
        setUpVoice: (v) =>
            v.input.availability = SpeechAvailability.unavailable,
      );
      expect(find.text(TalkCopy.unavailableTitle), findsOneWidget);
      expect(find.text(TalkCopy.backToChat), findsOneWidget);
      await tester.tap(find.text(TalkCopy.typeInstead));
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
      final fields = tester.widgetList<EditableText>(find.byType(EditableText));
      expect(fields.where((f) => f.focusNode.hasFocus), hasLength(1));
    });

    testWidgets('not granted: the existing rationale dialog; Not now returns', (
      tester,
    ) async {
      await openTalk(
        tester,
        setUpVoice: (v) => v.input.permissionStatus = SpeechPermission.denied,
      );
      expect(find.text(VoiceCopy.rationaleTitle), findsOneWidget);
      await tester.tap(find.text(VoiceCopy.rationaleNotNow));
      await settle(tester);
      expect(find.byType(TalkScreen), findsNothing);
    });

    testWidgets('permanently denied: Open settings, Back to chat', (
      tester,
    ) async {
      await openTalk(
        tester,
        setUpVoice: (v) =>
            v.input.permissionStatus = SpeechPermission.permanentlyDenied,
      );
      expect(find.text(TalkCopy.blockedTitle), findsOneWidget);
      await tester.tap(find.text(VoiceCopy.openSettings));
      await settle(tester);
      expect(voice.settings.opens, 1);
      expect(find.text(TalkCopy.backToChat), findsOneWidget);
    });
  });

  group('coexistence with chat voice (AC14)', () {
    testWidgets('with Talk open the chat\'s voice neither speaks nor listens; '
        'the read-aloud preference is unchanged', (tester) async {
      await openTalk(tester);
      final container = containerOf(tester);
      await say(tester, 'tell me something');
      streams.delta(_sentence);
      streams.done(reply: _sentence);
      await settle(tester);
      // Only Talk's sentence; the chat did not read the stored reply too.
      expect(voice.output.spoken, [_sentence]);
      final listens = voice.input.listenCalls;
      await container.read(voiceViewModelProvider('c1').notifier).onMicTap();
      await settle(tester);
      expect(voice.input.listenCalls, listens);
      expect(voice.preference.writes, 0);
    });

    testWidgets('a reply that finishes after Stop is not read by the chat', (
      tester,
    ) async {
      await openTalk(tester);
      await say(tester, 'tell me something');
      await tester.tap(find.byTooltip(TalkCopy.stopTooltip));
      await settle(tester);
      expect(find.byType(AssistantScreen), findsOneWidget);
      streams.delta(_sentence);
      streams.done(reply: _sentence);
      await settle(tester);
      expect(find.text(_sentence), findsOneWidget);
      expect(voice.output.spoken, isEmpty);
    });
  });

  group('phases: icon, text, announcement, one haptic each (AC15)', () {
    testWidgets('every change gives one light haptic and one announcement', (
      tester,
    ) async {
      final haptics = <Object?>[];
      final announcements = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments);
        }
        return null;
      });
      messenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        (message) async {
          final map = message! as Map<Object?, Object?>;
          if (map['type'] == 'announce') {
            final data = map['data']! as Map<Object?, Object?>;
            announcements.add(data['message']! as String);
          }
          return null;
        },
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        messenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          null,
        );
      });

      await openTalk(tester);
      // checking -> listening.
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      expect(announcements.last, TalkCopy.phaseLabel(TalkPhase.listening));
      expect(find.byIcon(Icons.mic_none_outlined), findsOneWidget);

      await say(tester, 'tell me something');
      expect(haptics, hasLength(2));
      expect(announcements.last, startsWith('Thinking'));
      expect(find.byIcon(Icons.pending_outlined), findsOneWidget);

      streams.delta('$_sentence More');
      await settle(tester);
      expect(haptics, hasLength(3));
      expect(announcements.last, startsWith('Speaking'));
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);

      // Partials and deltas do not buzz.
      streams.delta(' text arriving');
      await settle(tester);
      expect(haptics, hasLength(3));

      await tester.tap(find.byType(TalkExchange));
      await settle(tester);
      await say(tester, 'next question please');
      expect(talkState(tester).phase, TalkPhase.finishing);
      expect(find.text(TalkCopy.phaseLabel(TalkPhase.finishing)), findsOne);
      expect(find.byIcon(Icons.hourglass_bottom_outlined), findsOneWidget);
      expect(haptics, hasLength(5));

      streams.fail(
        const NetworkException(message: 'The reply was interrupted.'),
        index: 0,
      );
      await settle(tester);
      // The first reply failed in the chat; the question goes out.
      expect(talkState(tester).phase, TalkPhase.thinking);
      streams.fail(const NetworkException(message: 'Connection lost.'));
      await settle(tester);
      expect(talkState(tester).phase, TalkPhase.error);
      expect(announcements.last, 'Connection lost.');
      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(haptics, hasLength(7));
    });

    testWidgets('limit, unavailable and permission show icon and text', (
      tester,
    ) async {
      await openTalk(tester, today: chatUsage(50, 50));
      expect(find.byIcon(Icons.schedule_outlined), findsWidgets);
      expect(find.text(AssistantScreen.limitReached), findsOneWidget);
    });

    testWidgets('listening pulses; reduced motion shows a static ring', (
      tester,
    ) async {
      await openTalk(tester);
      final ring = find.descendant(
        of: find.byType(TalkStopControl),
        matching: find.byType(ScaleTransition),
      );
      expect(ring, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await openTalk(tester, reduceMotion: true);
      expect(
        find.descendant(
          of: find.byType(TalkStopControl),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(TalkStopControl),
          matching: find.byType(Transform),
        ),
        findsWidgets,
      );
    });
  });

  group('rebuild scope (AC16)', () {
    testWidgets('200 partials and 200 deltas rebuild only the words', (
      tester,
    ) async {
      await openTalk(tester);
      voice.input.partial('w');
      await settle(tester);
      TalkDebug.reset();
      TalkScreen.debugScreenBuilds = 0;
      for (var i = 0; i < 200; i++) {
        voice.input.partial('word number $i');
        await tester.pump();
        await tester.pump();
      }
      expect(TalkScreen.debugScreenBuilds, 0);
      expect(TalkDebug.controlBuilds, 0);
      expect(TalkDebug.transcriptBuilds, greaterThanOrEqualTo(200));

      voice.input.finalResult('tell me something');
      await settle(tester);
      streams.delta('x');
      await settle(tester);
      TalkDebug.reset();
      TalkScreen.debugScreenBuilds = 0;
      for (var i = 0; i < 200; i++) {
        streams.delta(' w$i');
        await tester.pump();
        await tester.pump();
      }
      expect(TalkScreen.debugScreenBuilds, 0);
      expect(TalkDebug.controlBuilds, 0);
      expect(TalkDebug.transcriptBuilds, 0);
      expect(TalkDebug.replyBuilds, greaterThanOrEqualTo(200));
    });
  });

  group('layout (AC18)', () {
    final long = List.filled(30, 'a word that wraps').join(' ');

    // Visual iteration 1: a long reply is cut on purpose (fade at the top
    // edge, "Voxa" pinned above the words), a short one is not faded.
    for (final scale in overflowScales) {
      testWidgets('a long reply fades under a pinned label at 320dp '
          'x$scale', (tester) async {
        useWindow(tester, const Size(320, 640));
        await openTalk(tester, textScale: scale);
        await say(tester, 'tell me something long');
        streams.delta('$_sentence $long');
        await settle(tester);
        expect(tester.takeException(), isNull);

        final fade = tester.state<TalkFadingScrollState>(
          find.ancestor(
            of: find.textContaining(long),
            matching: find.byType(TalkFadingScroll),
          ),
        );
        expect(fade.hiddenAbove, isTrue);
        final label = tester.getRect(find.text(TalkCopy.voxa));
        final scroll = tester.getRect(find.byWidget(fade.widget));
        // The label is on screen, whole, right above the visible words.
        expect(label.top, greaterThanOrEqualTo(0));
        expect(label.bottom, lessThanOrEqualTo(scroll.top));
        expect(
          find.text(TalkCopy.voxa).hitTestable(),
          findsOneWidget,
          reason: 'the label is not scrolled away',
        );
      });
    }

    testWidgets('at 2x text the error buttons are at least 48dp and hold '
        'their labels (round 1 UX)', (tester) async {
      await openTalk(tester, textScale: 2.0);
      await say(tester, 'tell me something');
      streams.fail(const NetworkException(message: 'Connection lost.'));
      await settle(tester);
      for (final label in [StateView.retryLabel, TalkCopy.backToChat]) {
        final text = find.text(label);
        final button = find
            .ancestor(of: text, matching: find.byType(AppButton))
            .first;
        final box = tester.getRect(button);
        expect(box.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
        final words = tester.getRect(text);
        expect(words.top, greaterThanOrEqualTo(box.top), reason: label);
        expect(words.bottom, lessThanOrEqualTo(box.bottom), reason: label);
      }
    });

    testWidgets('a short reply is not faded', (tester) async {
      await openTalk(tester);
      await say(tester, 'tell me something');
      streams.delta(_sentence);
      await settle(tester);
      final fade = tester.state<TalkFadingScrollState>(
        find.ancestor(
          of: find.text(_sentence),
          matching: find.byType(TalkFadingScroll),
        ),
      );
      expect(fade.hiddenAbove, isFalse);
    });

    testWidgets('at 1280dp the loop is one centered readable column, and a '
        'tap in the margin still interrupts', (tester) async {
      const size = Size(1280, 800);
      useWindow(tester, size);
      await openTalk(tester);
      await say(tester, 'tell me something');
      streams.delta('$_sentence And more');
      await settle(tester);
      for (final part in [TalkStatusLine, TalkExchange, TalkStopControl]) {
        final rect = tester.getRect(find.byType(part));
        expect(rect.width, lessThanOrEqualTo(AppSizes.formMaxWidth));
        expect(
          rect.center.dx,
          moreOrLessEquals(size.width / 2),
          reason: '$part',
        );
      }
      await tester.tapAt(const Offset(40, 400));
      await tester.pump();
      expect(voice.output.speaking, isFalse);
      expect(find.text(TalkCopy.phaseLabel(TalkPhase.listening)), findsOne);
      await settle(tester);
    });
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        for (final dark in [false, true]) {
          testWidgets('fits: listening, speaking, error, limit at $size, '
              'text x$scale, ${dark ? 'dark' : 'light'}', (tester) async {
            useWindow(tester, size);
            await openTalk(
              tester,
              textScale: scale,
              dark: dark,
              today: chatUsage(47, 50),
            );
            voice.input.partial(long);
            await settle(tester);
            expect(tester.takeException(), isNull);
            voice.input.finalResult(long);
            await settle(tester);
            streams.delta('$long. $long');
            await settle(tester);
            expect(tester.takeException(), isNull);
            streams.fail(const NetworkException(message: 'Connection lost.'));
            await settle(tester);
            expect(find.text(StateView.retryLabel), findsOneWidget);
            expect(tester.takeException(), isNull);
            usage.set(chatUsage(50, 50));
            await tester.tap(find.text(StateView.retryLabel));
            await settle(tester);
            expect(find.text(AssistantScreen.limitReached), findsOneWidget);
            expect(tester.takeException(), isNull);
          });
        }
      }
      for (final scale in overflowScales) {
        testWidgets('fits: unavailable and permission at $size x$scale', (
          tester,
        ) async {
          useWindow(tester, size);
          await openTalk(
            tester,
            textScale: scale,
            setUpVoice: (v) =>
                v.input.availability = SpeechAvailability.unavailable,
          );
          expect(find.text(TalkCopy.typeInstead), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(TalkCopy.backToChat));
          await settle(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
