import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';

import '../helpers/assistant_harness.dart';
import '../helpers/widget_harness.dart';

Finder get _mic => find.byKey(const ValueKey('mic'));

Finder get _input => find.byType(TextField);

Finder _tooltip(String message) => find.byTooltip(message);

Future<void> _tapMic(WidgetTester tester) async {
  await tester.tap(_mic);
  await settleAssistant(tester);
}

IconButton _micButton(WidgetTester tester) => tester.widget<IconButton>(
  find.descendant(of: _mic, matching: find.byType(IconButton)),
);

Future<void> _listen(WidgetTester tester, {String? words}) async {
  await _tapMic(tester);
  expect(_tooltip(VoiceCopy.stopListening), findsOneWidget);
  if (words != null) {
    voice.input.partial(words);
    await settleAssistant(tester);
  }
}

void main() {
  testWidgets('idle: big mic and the read-aloud switch, labelled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpAssistant(tester);
    expect(_tooltip(VoiceCopy.startVoice), findsOneWidget);
    expect(find.byIcon(Icons.mic_none_outlined), findsOneWidget);
    final micSize = tester.getSize(_mic);
    expect(micSize.width, greaterThanOrEqualTo(AppSizes.composerAction));
    expect(micSize.height, greaterThanOrEqualTo(AppSizes.composerAction));

    final toggle = _tooltip(VoiceCopy.readAloudOn);
    expect(toggle, findsOneWidget);
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
    expect(tester.getSize(toggle).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(toggle),
      matchesSemantics(
        isToggled: true,
        hasToggledState: true,
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
        isSelected: true,
        hasSelectedState: true,
        tooltip: VoiceCopy.readAloudOn,
      ),
    );
    semantics.dispose();
  });

  testWidgets('typing swaps the mic for Send; clearing brings it back', (
    tester,
  ) async {
    await pumpAssistant(tester);
    await tester.enterText(_input, 'Hello');
    await settleAssistant(tester);
    expect(_mic, findsNothing);
    expect(_tooltip(AssistantScreen.sendLabel), findsOneWidget);
    await tester.enterText(_input, '   ');
    await settleAssistant(tester);
    expect(_mic, findsOneWidget);
  });

  testWidgets('rationale: Not now asks nothing; Continue asks, then listens', (
    tester,
  ) async {
    await pumpAssistant(
      tester,
      setUpVoice: (v) => v.input.permissionStatus = SpeechPermission.denied,
    );
    await _tapMic(tester);
    expect(find.text(VoiceCopy.rationaleTitle), findsOneWidget);
    expect(find.text(VoiceCopy.rationaleMessage), findsOneWidget);
    await tester.tap(find.text(VoiceCopy.rationaleNotNow));
    await settleAssistant(tester);
    expect(find.text(VoiceCopy.rationaleTitle), findsNothing);
    expect(voice.input.initializeCalls, 0);
    expect(_tooltip(VoiceCopy.startVoice), findsOneWidget);

    await _tapMic(tester);
    await tester.tap(find.text(VoiceCopy.rationaleContinue));
    await settleAssistant(tester);
    expect(voice.input.initializeCalls, 1);
    expect(_tooltip(VoiceCopy.stopListening), findsOneWidget);
  });

  testWidgets('listening: live words, stop sends them like a typed message', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpAssistant(tester);
    await _listen(tester);
    expect(find.text(VoiceCopy.listeningPlaceholder), findsOneWidget);
    expect(find.byIcon(Icons.stop_outlined), findsOneWidget);
    expect(find.bySemanticsLabel(VoiceCopy.listening), findsOneWidget);

    voice.input.partial('Plan my');
    await settleAssistant(tester);
    expect(find.text('Plan my'), findsOneWidget);
    voice.input.partial('Plan my weekend');
    await settleAssistant(tester);
    expect(find.text('Plan my weekend'), findsOneWidget);
    expect(find.text(VoiceCopy.listeningPlaceholder), findsNothing);

    await _tapMic(tester);
    expect(voice.input.stopCalls, 1);
    expect(remote.sent, ['Plan my weekend']);
    // The transcript panel is gone; the words are a normal user bubble.
    expect(find.bySemanticsLabel('You said Plan my weekend'), findsOneWidget);
    expect(find.bySemanticsLabel(VoiceCopy.listening), findsNothing);
    // The text field still works.
    expect(tester.widget<TextField>(_input).controller!.text, isEmpty);
    semantics.dispose();
  });

  testWidgets('finishing shows a busy mic; requesting too', (tester) async {
    await pumpAssistant(
      tester,
      setUpVoice: (v) {
        v.input.finalOnStop = false;
        v.input.initializeGate = Completer();
      },
    );
    await _tapMic(tester);
    expect(_tooltip(VoiceCopy.startingVoice), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    voice.input.initializeGate!.complete(SpeechAvailability.available);
    await settleAssistant(tester);
    voice.input.partial('Hi');
    await settleAssistant(tester);
    await _tapMic(tester);
    expect(_tooltip(VoiceCopy.finishingVoice), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    voice.input
      ..finalResult('Hi')
      ..end();
    await settleAssistant(tester);
    expect(remote.sent, ['Hi']);
  });

  testWidgets('permanently denied: toast with Open settings', (tester) async {
    await pumpAssistant(
      tester,
      setUpVoice: (v) =>
          v.input.permissionStatus = SpeechPermission.permanentlyDenied,
    );
    await _tapMic(tester);
    expect(find.text(VoiceCopy.permanentlyDenied), findsOneWidget);
    await tester.tap(find.text(VoiceCopy.openSettings));
    await settleAssistant(tester);
    expect(voice.settings.opens, 1);
  });

  testWidgets('denied: a message, and the mic stays usable', (tester) async {
    await pumpAssistant(
      tester,
      setUpVoice: (v) => v.input
        ..permissionStatus = SpeechPermission.denied
        ..availability = SpeechAvailability.permissionDenied,
    );
    await _tapMic(tester);
    await tester.tap(find.text(VoiceCopy.rationaleContinue));
    await settleAssistant(tester);
    expect(find.text(VoiceCopy.permissionDenied), findsOneWidget);
    expect(_micButton(tester).onPressed, isNotNull);
  });

  testWidgets('unavailable: text fallback message, mic-off look', (
    tester,
  ) async {
    await pumpAssistant(
      tester,
      setUpVoice: (v) => v.input.availability = SpeechAvailability.unavailable,
    );
    await _tapMic(tester);
    expect(find.text(VoiceCopy.unavailable), findsOneWidget);
    expect(_tooltip(VoiceCopy.voiceUnavailable), findsOneWidget);
    expect(find.byIcon(Icons.mic_off_outlined), findsOneWidget);
    // Still announces why on tap; typing still works.
    expect(_micButton(tester).onPressed, isNotNull);
    await tester.enterText(_input, 'Typed instead');
    await settleAssistant(tester);
    await tester.tap(_tooltip(AssistantScreen.sendLabel));
    await settleAssistant(tester);
    expect(remote.sent, ['Typed instead']);
  });

  for (final (kind, message) in [
    (SpeechErrorKind.noSpeech, VoiceCopy.noSpeech),
    (SpeechErrorKind.networkRequired, VoiceCopy.networkRequired),
    (SpeechErrorKind.other, VoiceCopy.failed),
  ]) {
    testWidgets('error $kind: message, mic back to idle', (tester) async {
      await pumpAssistant(tester);
      await _listen(tester);
      voice.input.error(kind);
      await settleAssistant(tester);
      expect(find.text(message), findsOneWidget);
      expect(_tooltip(VoiceCopy.startVoice), findsOneWidget);
    });
  }

  testWidgets('mic disabled while a reply is pending', (tester) async {
    final gate = Completer<ChatExchange>();
    await pumpAssistant(tester, setUp: (r) => r.onSend = (_) => gate.future);
    await tester.enterText(_input, 'Question');
    await settleAssistant(tester);
    await tester.tap(_tooltip(AssistantScreen.sendLabel));
    await settleAssistant(tester);
    expect(_tooltip(VoiceCopy.voiceAfterReply), findsOneWidget);
    expect(_micButton(tester).onPressed, isNull);
    gate.complete(remote.exchange('Question'));
    await settleAssistant(tester);
  });

  testWidgets('over-long transcript lands in the text field, not sent', (
    tester,
  ) async {
    await pumpAssistant(tester);
    await _listen(tester);
    final long = 'word ' * 900;
    voice.input.finalResult(long);
    await settleAssistant(tester);
    expect(remote.sent, isEmpty);
    expect(find.text(VoiceCopy.tooLong), findsOneWidget);
    final field = tester.widget<TextField>(_input);
    expect(field.controller!.text, long.trim(), reason: 'not cut');
    final send = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.arrow_upward),
        matching: find.byType(IconButton),
      ),
    );
    expect(send.onPressed, isNull, reason: 'over the limit');
  });

  testWidgets('speaking: panel with Stop; Stop keeps TTS on', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpAssistant(tester);
    await tester.enterText(_input, 'Say hi');
    await settleAssistant(tester);
    await tester.tap(_tooltip(AssistantScreen.sendLabel));
    await settleAssistant(tester);
    expect(voice.output.spoken, ['Reply to Say hi']);
    expect(find.text(VoiceCopy.speakingLine), findsOneWidget);
    expect(find.bySemanticsLabel(VoiceCopy.speaking), findsOneWidget);

    await tester.tap(find.text(VoiceCopy.stopSpeaking));
    await settleAssistant(tester);
    expect(voice.output.speaking, isFalse);
    expect(find.text(VoiceCopy.speakingLine), findsNothing);
    expect(_tooltip(VoiceCopy.readAloudOn), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('history on open is not read aloud', (tester) async {
    await pumpAssistant(tester, messages: 6);
    expect(voice.output.spoken, isEmpty);
  });

  testWidgets('toggle off: stops speech, nothing read, stored', (tester) async {
    await pumpAssistant(tester);
    await tester.enterText(_input, 'One');
    await settleAssistant(tester);
    await tester.tap(_tooltip(AssistantScreen.sendLabel));
    await settleAssistant(tester);
    expect(voice.output.speaking, isTrue);

    await tester.tap(_tooltip(VoiceCopy.readAloudOn));
    await settleAssistant(tester);
    expect(voice.output.speaking, isFalse);
    expect(_tooltip(VoiceCopy.readAloudOff), findsOneWidget);
    expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);
    expect(voice.preference.value, isFalse);

    await tester.enterText(_input, 'Two');
    await settleAssistant(tester);
    await tester.tap(_tooltip(AssistantScreen.sendLabel));
    await settleAssistant(tester);
    expect(voice.output.spoken, ['Reply to One']);
  });

  testWidgets('a stored "off" is shown after a restart', (tester) async {
    await pumpAssistant(tester, setUpVoice: (v) => v.preference.value = false);
    expect(_tooltip(VoiceCopy.readAloudOff), findsOneWidget);
  });

  testWidgets('leaving the screen stops speech and cancels listening', (
    tester,
  ) async {
    await pumpAssistant(tester);
    await _listen(tester, words: 'half');
    final stops = voice.output.stopCalls;
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await settleAssistant(tester);
    expect(find.byType(AssistantScreen), findsNothing);
    expect(voice.input.cancelCalls, 1);
    expect(voice.output.stopCalls, greaterThan(stops));
    expect(remote.sent, isEmpty);
  });

  testWidgets('going to the background cancels listening', (tester) async {
    await pumpAssistant(tester);
    await _listen(tester, words: 'half');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await settleAssistant(tester);
    expect(voice.input.cancelCalls, 1);
    expect(remote.sent, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    // Frames resume in front: the transcript is gone, the mic is idle.
    await settleAssistant(tester);
    expect(find.text('half'), findsNothing);
    expect(find.byTooltip(VoiceCopy.startVoice), findsOneWidget);
  });

  testWidgets('a partial transcript rebuilds the status panel only', (
    tester,
  ) async {
    await pumpAssistant(tester, messages: 3, reduceMotion: true);
    await _listen(tester, words: 'Plan');
    final list = tester.widget(find.byType(ListView));
    final composer = tester.widget(_input);
    // Every element rebuilt during the next frame (debug builds only).
    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (element, _) =>
        rebuilt.add(element.widget.runtimeType.toString());
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    voice.input.partial('Plan my weekend');
    await tester.pump();
    await tester.pump();
    debugOnRebuildDirtyWidget = null;

    expect(find.text('Plan my weekend'), findsOneWidget);
    expect(rebuilt, contains('VoiceStatusPanel'));
    for (final type in [
      'AssistantScreen',
      'ListView',
      '_Bubble',
      'TextField',
    ]) {
      expect(rebuilt, isNot(contains(type)), reason: '$type rebuilt');
    }
    expect(identical(tester.widget(find.byType(ListView)), list), isTrue);
    expect(identical(tester.widget(_input), composer), isTrue);
  });

  testWidgets('listening pulses; reduced motion shows a static ring', (
    tester,
  ) async {
    await pumpAssistant(tester);
    await _listen(tester);
    expect(tester.hasRunningAnimations, isTrue);
    // The pulse repaints in its own layer, apart from the composer.
    expect(
      find.ancestor(
        of: find.descendant(of: _mic, matching: find.byType(ScaleTransition)),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
    voice.input.error(SpeechErrorKind.other);
    await settleAssistant(tester);

    await pumpAssistant(tester, reduceMotion: true);
    await _listen(tester);
    expect(tester.hasRunningAnimations, isFalse);
    final ring = tester.widget<Transform>(
      find.descendant(of: _mic, matching: find.byType(Transform)).first,
    );
    expect(
      ring.transform.getMaxScaleOnAxis(),
      closeTo(AppSizes.micRing / AppSizes.composerAction, 0.001),
    );
    expect(find.byIcon(Icons.stop_outlined), findsOneWidget);
    expect(find.text(VoiceCopy.listeningPlaceholder), findsOneWidget);
  });

  testWidgets('toggle change is announced politely', (tester) async {
    final announcements = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      (message) async {
        final data = (message as Map)['data'] as Map;
        announcements.add('${data['message']}');
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
    );
    await pumpAssistant(tester);
    await tester.tap(_tooltip(VoiceCopy.readAloudOn));
    await settleAssistant(tester);
    expect(announcements, contains(VoiceCopy.readAloudDisabled));
  });

  final longTranscript = List.filled(60, 'and then I said').join(' ');
  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets('fits: listening, speaking, keyboard at $size, '
            'text x$scale, ${dark ? 'dark' : 'light'}', (tester) async {
          useWindow(tester, size);
          await pumpAssistant(
            tester,
            messages: 6,
            textScale: scale,
            dark: dark,
          );
          await _listen(tester);
          expect(tester.takeException(), isNull);
          voice.input.partial(longTranscript);
          await settleAssistant(tester);
          expect(tester.takeException(), isNull);
          // The panel is bounded: it scrolls instead of pushing the composer.
          expect(tester.getRect(_input).bottom, lessThanOrEqualTo(size.height));

          voice.input.finalResult('Short question');
          await settleAssistant(tester);
          expect(find.text(VoiceCopy.speakingLine), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Keyboard open while the reply is read aloud.
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          addTearDown(tester.view.resetViewInsets);
          await tester.showKeyboard(_input);
          await settleAssistant(tester);
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(_input).bottom,
            lessThanOrEqualTo(size.height - 300),
          );
        });
      }
    }
  }
}
