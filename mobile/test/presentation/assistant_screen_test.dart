import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/fakes.dart';
import '../helpers/chat_fakes.dart';
import '../helpers/widget_harness.dart';

late FakeChatRemoteDataSource remote;

Future<void> pumpAssistant(
  WidgetTester tester, {
  int messages = 0,
  double textScale = 1.0,
  bool dark = false,
  bool reduceMotion = false,
  bool settle = true,
  void Function(FakeChatRemoteDataSource remote)? setUp,
}) async {
  remote = FakeChatRemoteDataSource(sampleMessages(messages));
  setUp?.call(remote);
  final container = ProviderContainer(
    overrides: [
      chatRemoteDataSourceProvider.overrideWithValue(remote),
      tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) =>
            AssistantScreen(conversationId: state.pathParameters['id']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpThemed(
    tester,
    const SizedBox(),
    router: router,
    textScale: textScale,
    dark: dark,
    reduceMotion: reduceMotion,
    wrap: (app) => UncontrolledProviderScope(container: container, child: app),
  );
  unawaited(router.push('/chat/c1'));
  if (settle) await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(AppMotion.tokens.short);
  }
}

Finder get _input => find.byType(TextField);

Finder get _send => find.byTooltip(AssistantScreen.sendLabel);

bool _sendEnabled(WidgetTester tester) =>
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byIcon(Icons.arrow_upward),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed !=
    null;

const _busy = ServerException(
  message: 'AI is busy, try again in a moment',
  statusCode: 503,
  code: ApiErrorCodes.aiProviderBusy,
);

void main() {
  testWidgets('empty: example prompts fill the input', (tester) async {
    await pumpAssistant(tester);
    expect(find.text(AssistantScreen.emptyTitle), findsOneWidget);
    expect(_sendEnabled(tester), isFalse);

    await tester.tap(find.text(AssistantScreen.examplePrompts.first));
    await tester.pump();
    expect(
      tester.widget<TextField>(_input).controller!.text,
      AssistantScreen.examplePrompts.first,
    );
    expect(_sendEnabled(tester), isTrue);
  });

  testWidgets('history loading shows message-shaped skeletons', (tester) async {
    final gate = Completer<MessagePage>();
    await pumpAssistant(
      tester,
      settle: false,
      setUp: (r) => r.onPage = (_) => gate.future,
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is AppSkeleton &&
            w.semanticsLabel == AssistantScreen.loadingHistory,
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    gate.complete(const MessagePage(items: [], hasMore: false));
    await _settle(tester);
  });

  testWidgets('load error: inline error with Retry', (tester) async {
    await pumpAssistant(
      tester,
      setUp: (r) =>
          r.onPage = (_) async =>
              throw const NetworkException(message: 'offline'),
    );
    expect(find.byType(StateView), findsOneWidget);
    remote.onPage = null;
    await tester.tap(find.text(StateView.retryLabel));
    await _settle(tester);
    expect(find.text(AssistantScreen.emptyTitle), findsOneWidget);
  });

  testWidgets('loaded: bubbles with You said / Assistant said labels', (
    tester,
  ) async {
    await pumpAssistant(tester, messages: 4);
    expect(find.bySemanticsLabel('You said Message 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Assistant said Message 3'), findsOneWidget);
    expect(find.byType(SelectableText), findsNWidgets(4));
    // Newest at the bottom.
    expect(
      tester.getCenter(find.text('Message 3')).dy,
      greaterThan(tester.getCenter(find.text('Message 0')).dy),
    );
  });

  testWidgets('sending: bubble at once, input cleared, thinking, reply', (
    tester,
  ) async {
    final gate = Completer<ChatExchange>();
    await pumpAssistant(tester, setUp: (r) => r.onSend = (_) => gate.future);

    await tester.enterText(_input, 'Hello there');
    await tester.pump();
    await tester.tap(_send);
    await tester.pump();

    expect(find.text('Hello there'), findsOneWidget);
    expect(tester.widget<TextField>(_input).controller!.text, isEmpty);
    expect(
      find.bySemanticsLabel(AssistantScreen.thinkingLabel),
      findsOneWidget,
    );
    await tester.enterText(_input, 'More');
    await tester.pump();
    expect(_sendEnabled(tester), isFalse, reason: 'one reply in flight');

    gate.complete(remote.exchange('Hello there'));
    await _settle(tester);
    expect(find.text('Reply to Hello there'), findsOneWidget);
    expect(find.bySemanticsLabel(AssistantScreen.thinkingLabel), findsNothing);
  });

  testWidgets('failure: mapped text, Retry resends, no duplicate', (
    tester,
  ) async {
    await pumpAssistant(
      tester,
      setUp: (r) => r.onSend = (_) async => throw _busy,
    );
    await tester.enterText(_input, 'Hello');
    await tester.pump();
    await tester.tap(_send);
    await _settle(tester);

    expect(find.text('AI is busy, try again in a moment'), findsOneWidget);
    remote.onSend = null;
    await tester.tap(find.text(StateView.retryLabel));
    await _settle(tester);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Reply to Hello'), findsOneWidget);
    expect(remote.sent, ['Hello', 'Hello']);
  });

  testWidgets('reduced motion: thinking dots are static', (tester) async {
    final gate = Completer<ChatExchange>();
    await pumpAssistant(
      tester,
      reduceMotion: true,
      setUp: (r) => r.onSend = (_) => gate.future,
    );
    await tester.enterText(_input, 'Hi');
    await tester.pump();
    await tester.tap(_send);
    await _settle(tester);
    List<double> opacities() => tester
        .widgetList<Opacity>(
          find.descendant(
            of: find.bySemanticsLabel(AssistantScreen.thinkingLabel),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity)
        .toList();
    expect(opacities(), [1, 1, 1]);
    await tester.pump(AppMotion.tokens.medium);
    expect(opacities(), [1, 1, 1]);
    gate.complete(remote.exchange('Hi'));
    await _settle(tester);
  });

  testWidgets('paging: scrolling up loads older messages', (tester) async {
    await pumpAssistant(tester, messages: 70);
    expect(remote.pageCalls, [null]);
    await tester.drag(find.byType(ListView), const Offset(0, 20000));
    await _settle(tester);
    expect(remote.pageCalls.length, greaterThan(1));
    expect(remote.pageCalls[1], 'm40');
  });

  testWidgets('conversation gone: pops back', (tester) async {
    await pumpAssistant(
      tester,
      setUp: (r) => r.onPage = (_) async => throw const ServerException(
        message: 'gone',
        statusCode: 404,
        code: ApiErrorCodes.conversationNotFound,
      ),
    );
    expect(find.byType(AssistantScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets('fits: loaded, failed and empty at $size, text x$scale, '
            '${dark ? 'dark' : 'light'}', (tester) async {
          useWindow(tester, size);
          await pumpAssistant(
            tester,
            messages: 6,
            textScale: scale,
            dark: dark,
            setUp: (r) => r.onSend = (_) async => throw _busy,
          );
          await tester.enterText(_input, longWord);
          await tester.pump();
          await tester.tap(_send);
          await _settle(tester);
          expect(tester.takeException(), isNull);

          await pumpAssistant(tester, textScale: scale, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.byType(AppSkeleton), findsNothing);
        });
      }
    }
  }

  testWidgets('keyboard open at 200% text: composer stays visible', (
    tester,
  ) async {
    useWindow(tester, const Size(360, 640));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await pumpAssistant(tester, messages: 6, textScale: 2.0);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_input).bottom, lessThanOrEqualTo(640 - 300));
  });
}
