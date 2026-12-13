import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/assistant_harness.dart';
import '../helpers/widget_harness.dart';

/// Spec 006 AC15-21: the live reply on the Assistant screen.
Finder get _input => find.byType(TextField);

Finder get _replying => find.bySemanticsLabel(AssistantScreen.replyingLabel);

Finder _reply(String text) => find.textContaining(text, findRichText: true);

late StreamController<ChatStreamEvent> _wire;

/// Opens the screen with a stream the test drives, and sends [text].
Future<void> _startTurn(
  WidgetTester tester, {
  String text = 'Hi',
  bool reduceMotion = false,
  double textScale = 1.0,
  bool dark = false,
  int messages = 0,
  Usage? usage,
}) async {
  await pumpAssistant(
    tester,
    usage: usage,
    messages: messages,
    reduceMotion: reduceMotion,
    textScale: textScale,
    dark: dark,
    setUp: (r) => r.onStream = (_, _) {
      _wire = StreamController<ChatStreamEvent>();
      return _wire.stream;
    },
  );
  await tester.enterText(_input, text);
  await tester.pump();
  await tester.tap(find.byTooltip(AssistantScreen.sendLabel));
  await settleAssistant(tester);
}

Future<void> _delta(WidgetTester tester, String text) async {
  _wire.add(ChatStreamDelta(text));
  await tester.pump();
  await tester.pump();
}

List<String> _recordAnnouncements(WidgetTester tester) {
  final announcements = <String>[];
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
    SystemChannels.accessibility,
    (message) async {
      final map = message as Map;
      if (map['type'] == 'announce') {
        announcements.add('${(map['data'] as Map)['message']}');
      }
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger
        .setMockDecodedMessageHandler<dynamic>(
          SystemChannels.accessibility,
          null,
        ),
  );
  return announcements;
}

ChatStreamFailed _busyFor(int seconds) => ChatStreamFailed(
  ServerException(
    message: 'AI is busy, try again in a moment',
    code: ApiErrorCodes.aiProviderBusy,
    retryAfterSeconds: seconds,
  ),
);

void main() {
  testWidgets('thinking until the first delta, then a bubble that grows; '
      'done swaps in the stored reply once', (tester) async {
    await _startTurn(tester);
    expect(find.text('Hi'), findsOneWidget, reason: 'user bubble at once');
    expect(find.bySemanticsLabel(AssistantScreen.thinkingLabel), findsOne);
    expect(_replying, findsNothing);

    await _delta(tester, 'Hello');
    expect(find.bySemanticsLabel(AssistantScreen.thinkingLabel), findsNothing);
    expect(_replying, findsOneWidget);
    expect(_reply('Hello'), findsOneWidget);
    await _delta(tester, ' there');
    expect(_reply('Hello there'), findsOneWidget);

    _wire.add(ChatStreamDone(remote.exchange('Hi')));
    await settleAssistant(tester);
    expect(_replying, findsNothing);
    expect(find.text('Reply to Hi'), findsOneWidget);
    expect(find.text('Hi'), findsOneWidget, reason: 'no duplicate');
  });

  testWidgets('a caret with motion; none with reduced motion', (tester) async {
    Finder fades() =>
        find.descendant(of: _replying, matching: find.byType(FadeTransition));
    await _startTurn(tester);
    await _delta(tester, 'Hello');
    expect(fades(), findsOneWidget);

    await _startTurn(tester, reduceMotion: true);
    await _delta(tester, 'Hello');
    expect(_reply('Hello'), findsOneWidget);
    expect(fades(), findsNothing);
  });

  testWidgets('50 deltas: no announcement; done: exactly one', (tester) async {
    final announcements = _recordAnnouncements(tester);
    await _startTurn(tester);
    for (var i = 0; i < 50; i++) {
      await _delta(tester, 'w$i ');
    }
    expect(announcements, isEmpty);
    _wire.add(ChatStreamDone(remote.exchange('Hi')));
    await settleAssistant(tester);
    expect(announcements, [AssistantScreen.repliedAnnouncement]);
  });

  testWidgets('error mid-stream: partial kept, marked interrupted (icon and '
      'text), no "replied" announcement, 48dp Retry and Discard', (
    tester,
  ) async {
    final announcements = _recordAnnouncements(tester);
    await _startTurn(tester);
    await _delta(tester, 'Partial answer');
    _wire.add(
      const ChatStreamFailed(NetworkException(message: 'Connection lost')),
    );
    await settleAssistant(tester);

    expect(_reply('Partial answer'), findsOneWidget);
    expect(
      find.textContaining(AssistantScreen.interruptedLabel),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.error_outline), findsWidgets);
    expect(announcements, isNot(contains(AssistantScreen.repliedAnnouncement)));
    for (final label in [StateView.retryLabel, AssistantScreen.discardLabel]) {
      final size = tester.getSize(
        find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
      );
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
    }
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    // Retry: a fresh turn with the same id replaces the partial.
    await tester.tap(find.text(StateView.retryLabel));
    await settleAssistant(tester);
    expect(_reply('Partial answer'), findsNothing);
    expect(remote.clientIds.toSet(), hasLength(1));
    _wire.add(ChatStreamDone(remote.exchange('Hi')));
    await settleAssistant(tester);
    expect(find.text('Reply to Hi'), findsOneWidget);
  });

  testWidgets('Discard drops the failed turn', (tester) async {
    await _startTurn(tester);
    await _delta(tester, 'Partial answer');
    _wire.add(const ChatStreamFailed(NetworkException(message: 'x')));
    await settleAssistant(tester);
    await tester.tap(find.text(AssistantScreen.discardLabel));
    await settleAssistant(tester);
    expect(_reply('Partial answer'), findsNothing);
    expect(find.text('Hi'), findsNothing);
  });

  testWidgets('BUSY: "Try again in N s", Retry disabled until then', (
    tester,
  ) async {
    await _startTurn(tester);
    _wire.add(_busyFor(3));
    await settleAssistant(tester);
    expect(find.text(AssistantScreen.retryIn(3)), findsOneWidget);
    TextButton retry() => tester.widget<TextButton>(
      find.ancestor(
        of: find.byIcon(Icons.schedule_outlined),
        matching: find.byType(TextButton),
      ),
    );
    expect(retry().onPressed, isNull);
    // The countdown is readable: muted ink, not the 38% disabled ink.
    final countdown = tester.widget<RichText>(
      find.descendant(
        of: find.text(AssistantScreen.retryIn(3)),
        matching: find.byType(RichText),
      ),
    );
    final scheme = Theme.of(
      tester.element(find.text(AssistantScreen.retryIn(3))),
    ).colorScheme;
    expect(countdown.text.style?.color, scheme.onSurfaceVariant);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AssistantScreen.retryIn(2)), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(StateView.retryLabel), findsOneWidget);
    await tester.tap(find.text(StateView.retryLabel));
    await settleAssistant(tester);
    expect(remote.sent, ['Hi', 'Hi']);
  });

  testWidgets('composer: Send disabled with a hint while streaming', (
    tester,
  ) async {
    await _startTurn(tester);
    await _delta(tester, 'Hello');
    await tester.enterText(_input, 'Next');
    await tester.pump();
    final send = find.byTooltip(AssistantScreen.sendPendingHint);
    expect(send, findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: send, matching: find.byType(IconButton)),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('rebuild scope: keystrokes and deltas do not rebuild the '
      'screen', (tester) async {
    await _startTurn(tester);
    await _delta(tester, 'First');
    AssistantScreen.debugScreenBuilds = 0;
    AssistantScreen.debugComposerBuilds = 0;
    AssistantScreen.debugReplyBuilds = 0;

    for (var i = 0; i < 20; i++) {
      await _delta(tester, ' w$i');
    }
    await tester.enterText(_input, 'a');
    await tester.pump();
    await tester.enterText(_input, 'ab');
    await tester.pump();

    expect(AssistantScreen.debugScreenBuilds, 0);
    expect(AssistantScreen.debugReplyBuilds, inInclusiveRange(1, 20));
    expect(AssistantScreen.debugComposerBuilds, greaterThanOrEqualTo(2));
  });

  testWidgets('leaving the screen cancels the stream', (tester) async {
    await _startTurn(tester);
    await _delta(tester, 'Hello');
    expect(remote.openStreams, 1);
    await tester.pageBack();
    await settleAssistant(tester);
    expect(remote.cancelledStreams, 1);
    expect(remote.openStreams, 0);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      testWidgets('fits: streaming and interrupted at $size, text x$scale', (
        tester,
      ) async {
        useWindow(tester, size);
        await _startTurn(tester, text: longWord, textScale: scale, messages: 4);
        await _delta(tester, '$longWord and more words to wrap the bubble');
        expect(tester.takeException(), isNull);
        _wire.add(_busyFor(12));
        await settleAssistant(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }

  group('daily limit (spec 008 AC17)', () {
    ChatStreamFailed limit(String kind) => ChatStreamFailed(
      ServerException(
        message: ApiErrorCodes.dailyLimitMessage,
        statusCode: 429,
        code: ApiErrorCodes.dailyLimitReached,
        retryAfterSeconds: 3 * 3600,
        resetsAt: DateTime.now().toUtc().add(const Duration(hours: 3)),
        limitKind: kind,
      ),
    );

    testWidgets('chat: a calm note with the reset time, the text kept, only '
        'Discard until the reset, the composer usable', (tester) async {
      await _startTurn(tester, text: 'Plan my week');
      _wire.add(limit(ApiErrorCodes.limitChat));
      await settleAssistant(tester);

      expect(find.textContaining('Daily limit reached.'), findsOneWidget);
      expect(find.textContaining('Replies start again at'), findsOneWidget);
      expect(find.text('Plan my week'), findsOneWidget);
      expect(find.textContaining(AssistantScreen.notSentLabel), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.textContaining('in about 3 hours'), findsOneWidget);
      // No disabled "Retry at" repeating the time: Retry appears at the reset.
      expect(find.text(StateView.retryLabel), findsNothing);
      expect(find.text(AssistantScreen.discardLabel), findsOneWidget);
      // The composer still takes text (images may still work).
      await tester.enterText(_input, 'Draw a fox');
      await tester.pump();
      expect(find.byTooltip(AssistantScreen.sendLabel), findsOneWidget);

      await tester.pump(const Duration(hours: 3, seconds: 1));
      expect(find.text(StateView.retryLabel), findsOneWidget);
    });

    testWidgets('chat used up in the counts: only the banner speaks (reset '
        'time and what still works), the turn has no second note', (
      tester,
    ) async {
      final usage = Usage(
        imageGenerationEnabled: true,
        resetsAt: DateTime.now().toUtc().add(const Duration(hours: 3)),
        chat: const UsageCount(used: 30, limit: 30),
        image: const UsageCount(used: 1, limit: 5),
      );
      await _startTurn(tester, text: 'Plan my week', usage: usage);
      _wire.add(limit(ApiErrorCodes.limitChat));
      await settleAssistant(tester);

      expect(find.textContaining(AssistantScreen.limitReached), findsNothing);
      expect(find.textContaining('Replies start again at'), findsNothing);
      expect(
        find.textContaining('Replies are used up for today.'),
        findsOneWidget,
      );
      expect(find.textContaining('Resets at'), findsOneWidget);
      expect(find.text('Plan my week'), findsOneWidget);
    });

    testWidgets('image: its own message', (tester) async {
      await _startTurn(tester, text: 'Draw a fox');
      _wire.add(limit(ApiErrorCodes.limitImage));
      await settleAssistant(tester);
      expect(find.textContaining('Daily image limit reached.'), findsOneWidget);
      expect(find.textContaining('You can still chat.'), findsOneWidget);
    });

    testWidgets('one reply at a time: the text and a short countdown', (
      tester,
    ) async {
      await _startTurn(tester);
      _wire.add(
        const ChatStreamFailed(
          ServerException(
            message: ApiErrorCodes.tooManyStreamsMessage,
            statusCode: 429,
            code: ApiErrorCodes.tooManyStreams,
            retryAfterSeconds: 3,
          ),
        ),
      );
      await settleAssistant(tester);
      expect(
        find.textContaining('One reply at a time. Try again in a moment.'),
        findsOneWidget,
      );
      expect(find.text(AssistantScreen.retryIn(3)), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(StateView.retryLabel), findsOneWidget);
    });

    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        testWidgets('fits: limit note at $size, text x$scale', (tester) async {
          useWindow(tester, size);
          await _startTurn(tester, textScale: scale);
          _wire.add(limit(ApiErrorCodes.limitImage));
          await settleAssistant(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
