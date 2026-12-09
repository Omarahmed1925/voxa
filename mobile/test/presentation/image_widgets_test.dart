import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/presentation/images/image_bubble.dart';
import 'package:voxa/presentation/images/image_viewer.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/widgets/api_image.dart';

import '../helpers/assistant_harness.dart';
import '../helpers/chat_fakes.dart';
import '../helpers/image_fakes.dart';
import '../helpers/widget_harness.dart';

const _prompt = 'Draw a watercolor fox in a snowy forest at dawn';

/// Spec 007 AC22-AC24, AC28: the image bubble, the viewer, the pending
/// bubble and the image affordances that only show with the flag on.
void main() {
  late ui.Image solid;

  setUpAll(() async {
    solid = await createTestImage(width: 8, height: 8);
  });

  Future<void> pumpWithImage(
    WidgetTester tester, {
    bool loads = true,
    bool hang = false,
    double textScale = 1.0,
    bool dark = false,
    bool reduceMotion = false,
  }) => pumpAssistant(
    tester,
    textScale: textScale,
    dark: dark,
    reduceMotion: reduceMotion,
    imagesEnabled: true,
    testImages: FakeImages(image: loads ? solid : null, hang: hang),
    setUp: (r) => r.stored.addAll([
      ...sampleMessages(2),
      imageMessage(1, prompt: _prompt),
    ]),
  );

  group('image bubble', () {
    testWidgets('caption, one semantics node, opens the viewer', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpWithImage(tester);
      expect(find.byType(ImageBubble), findsOneWidget);
      expect(find.text(_prompt), findsOneWidget);
      expect(images.requests, contains(imagePath(1)));
      expect(
        find.bySemanticsLabel('Generated image: $_prompt'),
        findsOneWidget,
      );
      final node = tester.getSemantics(find.byType(ImageBubble));
      expect(node.flagsCollection.isButton, isTrue);
      expect(find.text(ApiImage.failedLabel), findsNothing);

      await tester.tap(find.byType(ImageBubble));
      await settleAssistant(tester);
      expect(find.byType(ImageViewer), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a failed image: icon and "Couldn\'t load image"; a tap tries '
        'again; never a broken box', (tester) async {
      await pumpWithImage(tester, loads: false);
      expect(find.text(ApiImage.failedLabel), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      final before = images.requests.length;
      await tester.tap(find.text(ApiImage.failedLabel));
      await settleAssistant(tester);
      expect(images.requests.length, greaterThan(before));
      expect(tester.takeException(), isNull);
    });

    testWidgets('decoded at the bubble width, not the file width (round 2)', (
      tester,
    ) async {
      await pumpWithImage(tester);
      final index = images.requests.indexOf(imagePath(1));
      expect(index, isNonNegative);
      final width = tester.getSize(find.byType(AspectRatio).first).width;
      final dpr = tester.view.devicePixelRatio;
      expect(images.cacheWidths[index], (width * dpr).round());
    });

    testWidgets('bubble width follows 004\'s rule and is capped on tablets', (
      tester,
    ) async {
      useWindow(tester, const Size(1280, 800));
      await pumpWithImage(tester);
      final width = tester.getSize(find.byType(AspectRatio).first).width;
      expect(width, lessThanOrEqualTo(AppSizes.imageBubbleMaxWidth));
      useWindow(tester, const Size(320, 640));
      await pumpWithImage(tester);
      final phone = tester.getSize(find.byType(AspectRatio).first).width;
      expect(
        phone,
        lessThanOrEqualTo((320 - 32) * AppSizes.bubbleMaxWidthFactor),
      );
    });
  });

  group('viewer', () {
    Future<void> openViewer(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      await pumpWithImage(tester, reduceMotion: reduceMotion);
      await tester.tap(find.byType(ImageBubble));
      await settleAssistant(tester);
    }

    testWidgets('pinch zoom, a 48dp Close with a label, the prompt, dark on '
        'a scrim', (tester) async {
      await openViewer(tester);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final close = find.byTooltip(ImageViewer.closeLabel);
      expect(close, findsOneWidget);
      final size = tester.getSize(close);
      expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(find.bySemanticsLabel('Generated image: $_prompt'), findsWidgets);
      final scaffold = tester.widget<Scaffold>(
        find.descendant(
          of: find.byType(ImageViewer),
          matching: find.byType(Scaffold),
        ),
      );
      expect(scaffold.backgroundColor, const Color(0xFF000000));
      // Opened from the chat: no "Go to conversation".
      expect(find.text(ImageViewer.openConversationLabel), findsNothing);

      await tester.tap(close);
      await settleAssistant(tester);
      expect(find.byType(ImageViewer), findsNothing);
    });

    testWidgets('close and caption are high contrast on the scrim; the full '
        'image is decoded (round 2)', (tester) async {
      await openViewer(tester);
      final scheme = Theme.of(
        tester.element(find.byTooltip(ImageViewer.closeLabel)),
      ).colorScheme;
      final close = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.close),
          matching: find.byType(IconButton),
        ),
      );
      final states = <WidgetState>{};
      expect(close.style?.foregroundColor?.resolve(states), scheme.onSurface);
      expect(
        close.style?.backgroundColor?.resolve(states),
        scheme.surfaceContainerHigh,
      );
      final caption = tester.widget<Text>(
        find.descendant(
          of: find.byType(ImageViewer),
          matching: find.text(_prompt),
        ),
      );
      expect(caption.style?.color, scheme.onSurface);
      expect(caption.maxLines, isNull);
      expect(images.cacheWidths.last, isNull);
    });

    testWidgets('loading: a square skeleton tile, never a spinner (round 2)', (
      tester,
    ) async {
      await pumpWithImage(tester, hang: true);
      await tester.tap(find.byType(ImageBubble));
      await settleAssistant(tester);
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final tile = find.descendant(
        of: find.byType(ImageViewer),
        matching: find.bySemanticsLabel(ApiImage.loadingLabel),
      );
      expect(tile, findsOneWidget);
      final size = tester.getSize(tile);
      expect(size.width, closeTo(size.height, 0.01));
    });

    testWidgets('the back gesture closes it', (tester) async {
      await openViewer(tester);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).last,
      );
      await navigator.maybePop();
      await settleAssistant(tester);
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.byType(ImageBubble), findsOneWidget);
    });

    testWidgets('reduced motion: no Hero flight, no fade', (tester) async {
      await openViewer(tester, reduceMotion: true);
      await tester.pump();
      expect(find.byType(ImageViewer), findsOneWidget);
      final modes = tester.widgetList<HeroMode>(find.byType(HeroMode));
      expect(modes.every((m) => !m.enabled), isTrue);
    });
  });

  group('creating an image', () {
    testWidgets('pending IMAGE shows "Creating your image" in place of the '
        'thinking dots; done shows the image', (tester) async {
      final semantics = tester.ensureSemantics();
      late StreamController<ChatStreamEvent> wire;
      await pumpAssistant(
        tester,
        imagesEnabled: true,
        testImages: FakeImages(image: solid),
        setUp: (r) => r.onStream = (_, _) {
          wire = StreamController<ChatStreamEvent>();
          return wire.stream;
        },
      );
      await tester.enterText(find.byType(TextField), 'Draw a fox');
      await tester.pump();
      await tester.tap(find.byTooltip(AssistantScreen.sendLabel));
      await settleAssistant(tester);
      expect(find.byType(ImagePendingBubble), findsNothing);
      wire.add(const ChatStreamImagePending());
      await settleAssistant(tester);
      expect(find.byType(ImagePendingBubble), findsOneWidget);
      expect(find.bySemanticsLabel(ImagePendingBubble.label), findsOneWidget);
      // A skeleton tile with a still mark, never a spinner (round 2).
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byIcon(Icons.auto_awesome_outlined), findsOneWidget);
      expect(
        find.bySemanticsLabel(AssistantScreen.thinkingLabel),
        findsNothing,
      );
      // A long wait is fine (heartbeats keep the stream open).
      await tester.pump(const Duration(seconds: 60));
      expect(find.byType(ImagePendingBubble), findsOneWidget);

      wire.add(ChatStreamDone(imageExchange('Draw a fox')));
      await settleAssistant(tester);
      expect(find.byType(ImagePendingBubble), findsNothing);
      expect(find.byType(ImageBubble), findsOneWidget);
      unawaited(wire.close());
      semantics.dispose();
    });
  });

  group('image affordances follow the flag (AC22)', () {
    for (final enabled in [false, true]) {
      testWidgets('flag ${enabled ? 'on' : 'off'}: hint and image suggestion', (
        tester,
      ) async {
        await pumpAssistant(tester, imagesEnabled: enabled);
        final hint = find.text(AssistantScreen.inputHintImages);
        final suggestion = find.text(AssistantScreen.imagePrompt);
        expect(hint, enabled ? findsOneWidget : findsNothing);
        expect(suggestion, enabled ? findsOneWidget : findsNothing);
        expect(
          find.text(AssistantScreen.inputHint),
          enabled ? findsNothing : findsOneWidget,
        );
      });
    }

    for (final size in [const Size(320, 640), const Size(411, 914)]) {
      testWidgets('the image hint is never cut at 200% text, $size '
          '(round 2)', (tester) async {
        useWindow(tester, size);
        await pumpAssistant(tester, imagesEnabled: true, textScale: 2.0);
        final hint = find.text(AssistantScreen.inputHintImages);
        expect(hint, findsOneWidget);
        // Wraps to a second line instead of an ellipsis after one. (The test
        // font is far wider than the app's, so the real fit is checked on
        // the device screenshots, v2-chat-*-text200.)
        expect(tester.widget<Text>(hint).maxLines, 2);
        final paragraph = tester.renderObject<RenderParagraph>(hint);
        expect(
          paragraph.size.height,
          greaterThan(paragraph.text.style!.fontSize! * 2 * 1.5),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('flags still loading: hidden (fail closed)', (tester) async {
      await pumpAssistant(tester, imagesEnabled: null);
      expect(find.text(AssistantScreen.imagePrompt), findsNothing);
      expect(find.text(AssistantScreen.inputHint), findsOneWidget);
    });
  });

  group('fits (visual-review.md §4)', () {
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        for (final dark in [false, true]) {
          testWidgets(
            'image bubble, failed image, pending and viewer at $size, '
            'text x$scale, ${dark ? 'dark' : 'light'}',
            (tester) async {
              useWindow(tester, size);
              await pumpWithImage(tester, textScale: scale, dark: dark);
              expect(tester.takeException(), isNull);
              await tester.tap(find.byType(ImageBubble));
              await settleAssistant(tester);
              expect(tester.takeException(), isNull);

              await pumpWithImage(
                tester,
                loads: false,
                textScale: scale,
                dark: dark,
              );
              expect(tester.takeException(), isNull);

              late StreamController<ChatStreamEvent> wire;
              await pumpAssistant(
                tester,
                textScale: scale,
                dark: dark,
                imagesEnabled: true,
                setUp: (r) => r.onStream = (_, _) {
                  wire = StreamController<ChatStreamEvent>();
                  return wire.stream;
                },
              );
              await tester.enterText(find.byType(TextField), longWord);
              await tester.pump();
              await tester.tap(find.byTooltip(AssistantScreen.sendLabel));
              await settleAssistant(tester);
              wire.add(const ChatStreamImagePending());
              await settleAssistant(tester);
              expect(find.byType(ImagePendingBubble), findsOneWidget);
              expect(tester.takeException(), isNull);
              unawaited(wire.close());
            },
          );
        }
      }
    }
  });
}
