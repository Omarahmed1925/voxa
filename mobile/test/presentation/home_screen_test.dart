import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/util/breakable_email.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';
import 'package:voxa/widgets/app_list_row.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';
import '../helpers/widget_harness.dart';

const _offline = NetworkException(
  message: "Can't connect. Check your internet connection and try again.",
);

late FakeConversationRemoteDataSource remote;
late GoRouter homeRouter;

/// Home on its own, with the fake API, a fixed clock and real view models.
Future<void> pumpHome(
  WidgetTester tester, {
  List<Conversation>? items,
  double textScale = 1.0,
  bool dark = false,
  bool reduceMotion = false,
  bool settle = true,
  void Function(FakeConversationRemoteDataSource remote)? setUp,
}) async {
  remote = FakeConversationRemoteDataSource(items ?? sampleConversations(5));
  setUp?.call(remote);
  final container = ProviderContainer(
    overrides: [
      conversationRemoteDataSourceProvider.overrideWithValue(remote),
      clockProvider.overrideWithValue(() => testNow),
      tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) =>
            Scaffold(body: Text('chat ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  homeRouter = router;
  await pumpThemed(
    tester,
    const HomeScreen(),
    router: router,
    wrapInScaffold: false,
    textScale: textScale,
    dark: dark,
    reduceMotion: reduceMotion,
    wrap: (app) => UncontrolledProviderScope(container: container, child: app),
  );
  if (settle) await _settle(tester);
}

/// Bounded settle: skeleton shimmers never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(AppMotion.tokens.short);
  }
}

Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(AppListRow));

Finder _toast(String text) => find.descendant(
  of: find.byType(ToastCard),
  matching: find.textContaining(text),
);

Future<void> _openMenu(WidgetTester tester, String title, String item) async {
  await tester.tap(
    find.descendant(of: _row(title), matching: find.byTooltip('More options')),
  );
  await _settle(tester);
  await tester.tap(find.text(item).last);
  await _settle(tester);
}

Finder get _dialogConfirm => find.descendant(
  of: find.byType(Dialog),
  matching: find.byType(FilledButton),
);

void main() {
  group('states', () {
    testWidgets('loading: a skeleton after 200ms, never a page spinner', (
      tester,
    ) async {
      final gate = Completer<ConversationPage>();
      await pumpHome(
        tester,
        settle: false,
        setUp: (r) => r.onList = (_, _) => gate.future,
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel(HomeScreen.loadingLabel), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.bySemanticsLabel(HomeScreen.loadingLabel), findsOneWidget);
      expect(find.byType(AppListRowSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);

      gate.complete(remote.pageOf(0, 20));
      await _settle(tester);
      expect(find.text('Chat 0'), findsOneWidget);
    });

    testWidgets('empty: one serif line, a filled "New chat", no FAB', (
      tester,
    ) async {
      await pumpHome(tester, items: []);

      expect(find.text(HomeScreen.emptyTitle), findsOneWidget);
      expect(find.byIcon(Icons.graphic_eq_outlined), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, HomeScreen.newChat),
        findsOneWidget,
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.textContaining('!'), findsNothing);
    });

    testWidgets(
      'empty: "New chat" creates one, shows it on top, then the FAB',
      (tester) async {
        await pumpHome(tester, items: []);

        await tester.tap(find.widgetWithText(FilledButton, HomeScreen.newChat));
        await _settle(tester);

        expect(remote.createCalls, 1);
        // The new chat opens at once; back on Home it is the top row.
        expect(find.text('chat new-0'), findsOneWidget);
        homeRouter.pop();
        await _settle(tester);
        expect(_row('New chat'), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsOneWidget);
      },
    );

    testWidgets('error: plain words and Retry, never exception text', (
      tester,
    ) async {
      await pumpHome(
        tester,
        setUp: (r) => r.onList = (_, _) async => throw _offline,
      );

      expect(find.text(HomeScreen.errorTitle), findsOneWidget);
      expect(find.text(HomeScreen.errorMessage), findsOneWidget);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);

      remote.onList = null;
      await tester.tap(find.text(StateView.retryLabel));
      await _settle(tester);
      expect(find.text('Chat 0'), findsOneWidget);
    });

    testWidgets('populated: recency headers, muted dates, extended FAB', (
      tester,
    ) async {
      Conversation at(String id, DateTime when) =>
          Conversation(id: id, title: id, createdAt: when, updatedAt: when);
      await pumpHome(
        tester,
        items: [
          at('Morning notes', DateTime(2026, 12, 6, 9, 5)),
          at('Late call', DateTime(2026, 12, 5, 22, 30)),
          at('Weekend plan', DateTime(2026, 12, 2, 12)),
          at('Old idea', DateTime(2026, 10, 14, 8)),
          at('Last year', DateTime(2025, 11, 3, 8)),
        ],
      );

      for (final header in [
        'Today',
        'Yesterday',
        'Previous 7 days',
        'Earlier',
      ]) {
        expect(find.text(header), findsOneWidget);
      }
      expect(find.text('9:05 AM'), findsOneWidget);
      expect(find.text('10:30 PM'), findsOneWidget);
      expect(find.text('Dec 2'), findsOneWidget);
      expect(find.text('Oct 14'), findsOneWidget);
      expect(find.text('Nov 3, 2025'), findsOneWidget);
      final fab = tester.widget<FloatingActionButton>(
        find.byType(FloatingActionButton),
      );
      expect(fab.isExtended, isTrue);
      expect(
        find.descendant(
          of: find.byType(FloatingActionButton),
          matching: find.text(HomeScreen.newChat),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tapping a row opens /chat/:id; back refreshes the list', (
      tester,
    ) async {
      await pumpHome(tester);
      final listCallsBefore = remote.listCalls.length;

      await tester.tap(find.text('Chat 1'));
      await _settle(tester);
      expect(find.text('chat ${remote.items[1].id}'), findsOneWidget);
      expect(find.byType(ToastCard), findsNothing);

      homeRouter.pop();
      await _settle(tester);
      expect(remote.listCalls.length, greaterThan(listCallsBefore));
    });

    testWidgets('the last row clears the FAB at 200% text', (tester) async {
      useWindow(tester, const Size(360, 640));
      await pumpHome(tester, textScale: 2.0, items: sampleConversations(12));

      await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
      await _settle(tester);
      final fab = tester.getRect(find.byType(FloatingActionButton));
      final last = tester.getRect(_row('Chat 11'));
      expect(last.bottom, lessThanOrEqualTo(fab.top));
    });

    testWidgets('a failed refresh keeps the rows and shows an error toast', (
      tester,
    ) async {
      await pumpHome(tester);
      remote.onList = (_, _) async => throw _offline;

      await tester.fling(find.text('Chat 0'), const Offset(0, 400), 1000);
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Chat 0'), findsOneWidget);
      expect(_toast("Couldn't refresh conversations"), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ToastCard),
          matching: find.text(StateView.retryLabel),
        ),
        findsOneWidget,
      );
    });
  });

  group('pagination (ui-system.md §4A)', () {
    testWidgets('prefetches the next page, de-duplicated, then the end', (
      tester,
    ) async {
      await pumpHome(tester, items: sampleConversations(45));
      expect(remote.listCalls, [0]);

      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await _settle(tester);
      expect(remote.listCalls, [0, 1]);

      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await _settle(tester);
      }
      expect(remote.listCalls, [0, 1, 2]);
      expect(find.text(HomeScreen.endLabel), findsOneWidget);
      expect(find.text('Chat 44'), findsOneWidget);
      expect(find.byType(AppListRowSkeleton), findsNothing);
    });

    testWidgets('footer skeleton while loading; no second request', (
      tester,
    ) async {
      await pumpHome(tester, items: sampleConversations(45));
      final gate = Completer<ConversationPage>();
      remote.onList = (_, _) => gate.future;

      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pump();

      expect(find.bySemanticsLabel('Loading more conversations'), findsOne);
      expect(remote.listCalls, [0, 1]);
      gate.complete(remote.pageOf(1, 20));
      await _settle(tester);
    });

    testWidgets('a failed page: rows stay, inline Retry, no toast', (
      tester,
    ) async {
      await pumpHome(tester, items: sampleConversations(45));
      remote.onList = (_, _) async => throw _offline;

      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await _settle(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await _settle(tester);

      expect(find.text("Couldn't load more conversations"), findsOneWidget);
      expect(find.byType(ToastCard), findsNothing);
      expect(remote.listCalls, [0, 1]); // paused until Retry
      expect(find.text('Chat 19'), findsOneWidget);

      remote.onList = null;
      await tester.tap(find.text(StateView.retryLabel));
      await _settle(tester);
      expect(remote.listCalls, [0, 1, 1]);
      expect(find.text("Couldn't load more conversations"), findsNothing);
    });

    testWidgets('a short list shows no end marker', (tester) async {
      await pumpHome(tester);

      expect(find.text(HomeScreen.endLabel), findsNothing);
    });
  });

  group('create', () {
    testWidgets('the FAB creates once while in flight, row on top, toast', (
      tester,
    ) async {
      final gate = Completer<Conversation>();
      await pumpHome(
        tester,
        setUp: (r) => r.onCreate = () async {
          final created = await gate.future;
          r.items.insert(0, created);
          return created;
        },
      );

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      expect(remote.createCalls, 1);
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .onPressed,
        isNull,
      );

      gate.complete(
        Conversation(
          id: 'fresh',
          title: 'New chat',
          createdAt: testNow,
          updatedAt: testNow,
        ),
      );
      await _settle(tester);
      expect(find.text('chat fresh'), findsOneWidget);
      homeRouter.pop();
      await _settle(tester);
      expect(
        tester.getTopLeft(_row('New chat')).dy,
        lessThan(tester.getTopLeft(_row('Chat 0')).dy),
      );
    });

    testWidgets('a failed create shows an error toast with Retry', (
      tester,
    ) async {
      await pumpHome(
        tester,
        setUp: (r) => r.onCreate = () async => throw _offline,
      );

      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);

      expect(_toast("Couldn't create a chat"), findsOneWidget);
      remote.onCreate = null;
      await tester.tap(
        find.descendant(
          of: find.byType(ToastCard),
          matching: find.text(StateView.retryLabel),
        ),
      );
      await _settle(tester);
      expect(find.text('chat new-0'), findsOneWidget);
    });
  });

  group('rename (ui-system.md §4B)', () {
    testWidgets('menu opens the dialog prefilled; inline errors; success', (
      tester,
    ) async {
      await pumpHome(tester);
      await _openMenu(tester, 'Chat 1', 'Rename');

      expect(find.text('Rename conversation'), findsOneWidget);
      final field = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, 'Chat 1');
      // Untouched: no error yet.
      expect(find.text("Title can't be empty"), findsNothing);

      await tester.enterText(field, '   ');
      await tester.tap(_dialogConfirm);
      await tester.pump();
      expect(find.text("Title can't be empty"), findsOneWidget);
      expect(remote.renameCalls, isEmpty);

      await tester.enterText(field, 'a' * 101);
      await tester.pump();
      expect(find.text('Up to 100 characters'), findsOneWidget);

      await tester.enterText(field, '  Trip ideas ');
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(find.byType(Dialog), findsNothing);
      expect(remote.renameCalls.single, ('conv-1', 'Trip ideas'));
      expect(_row('Trip ideas'), findsOneWidget);
      expect(_toast('Conversation renamed'), findsOneWidget);
    });

    testWidgets('long-press opens rename too', (tester) async {
      await pumpHome(tester);

      await tester.longPress(find.text('Chat 2'));
      await _settle(tester);

      expect(find.text('Rename conversation'), findsOneWidget);
    });

    testWidgets('a server rejection stays on the field; dialog stays open', (
      tester,
    ) async {
      await pumpHome(
        tester,
        setUp: (r) => r.onRename = (_, _) async => throw const ServerException(
          message: 'bad',
          statusCode: 400,
          code: 'VALIDATION_ERROR',
        ),
      );
      await _openMenu(tester, 'Chat 1', 'Rename');

      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        'Looks fine',
      );
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text("This title can't be used"), findsOneWidget);
      expect(find.byType(ToastCard), findsNothing);
    });

    testWidgets('offline: the title rolls back, error toast with Retry', (
      tester,
    ) async {
      await pumpHome(
        tester,
        setUp: (r) => r.onRename = (_, _) async => throw _offline,
      );
      await _openMenu(tester, 'Chat 1', 'Rename');

      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        'Trip ideas',
      );
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(find.byType(Dialog), findsNothing);
      expect(_row('Chat 1'), findsOneWidget);
      expect(find.text('Trip ideas'), findsNothing);
      expect(_toast("Couldn't rename the conversation"), findsOneWidget);
    });

    testWidgets('404: the row is removed with an info toast', (tester) async {
      await pumpHome(tester);
      remote.items.removeWhere((c) => c.id == 'conv-1');
      await _openMenu(tester, 'Chat 1', 'Rename');

      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        'Trip ideas',
      );
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(_row('Chat 1'), findsNothing);
      expect(_toast('already deleted'), findsOneWidget);
    });
  });

  group('delete (permanent, always confirmed)', () {
    testWidgets('menu: Cancel keeps the row; Delete removes it with a toast', (
      tester,
    ) async {
      await pumpHome(tester);
      await _openMenu(tester, 'Chat 2', 'Delete');

      expect(find.text('Delete conversation?'), findsOneWidget);
      expect(
        find.text(
          'This permanently deletes the conversation and its messages.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(_row('Chat 2'), findsOneWidget);
      expect(remote.deleteCalls, isEmpty);

      await _openMenu(tester, 'Chat 2', 'Delete');
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(remote.deleteCalls, ['conv-2']);
      expect(_row('Chat 2'), findsNothing);
      expect(_toast('Conversation deleted'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('swipe opens the dialog; Cancel brings the row back', (
      tester,
    ) async {
      await pumpHome(tester);

      await tester.drag(find.text('Chat 3'), const Offset(-600, 0));
      await _settle(tester);
      expect(find.text('Delete conversation?'), findsOneWidget);
      expect(remote.deleteCalls, isEmpty);

      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(_row('Chat 3'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.drag(find.text('Chat 3'), const Offset(-600, 0));
      await _settle(tester);
      await tester.tap(_dialogConfirm);
      await _settle(tester);
      expect(remote.deleteCalls, ['conv-3']);
      expect(_row('Chat 3'), findsNothing);
    });

    testWidgets('semantics actions reach Rename and Delete without a swipe', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpHome(tester);

      final node = tester.getSemantics(_row('Chat 1'));
      final ids = node.getSemanticsData().customSemanticsActionIds;
      const delete = CustomSemanticsAction(label: 'Delete');
      const rename = CustomSemanticsAction(label: 'Rename');
      expect(ids, contains(CustomSemanticsAction.getIdentifier(delete)));
      expect(ids, contains(CustomSemanticsAction.getIdentifier(rename)));

      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          viewId: tester.view.viewId,
          nodeId: node.id,
          arguments: CustomSemanticsAction.getIdentifier(delete),
        ),
      );
      await _settle(tester);
      expect(find.text('Delete conversation?'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a failed delete restores the row with an error toast', (
      tester,
    ) async {
      await pumpHome(
        tester,
        setUp: (r) => r.onDelete = (_) async => throw _offline,
      );
      await _openMenu(tester, 'Chat 2', 'Delete');
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(_row('Chat 2'), findsOneWidget);
      expect(_toast("Couldn't delete the conversation"), findsOneWidget);
    });

    testWidgets('404 on delete: already gone, info toast', (tester) async {
      await pumpHome(tester);
      remote.items.removeWhere((c) => c.id == 'conv-2');
      await _openMenu(tester, 'Chat 2', 'Delete');
      await tester.tap(_dialogConfirm);
      await _settle(tester);

      expect(_row('Chat 2'), findsNothing);
      expect(_toast('already deleted'), findsOneWidget);
    });
  });

  group('layout', () {
    testWidgets('expanded width: rows keep a readable, centered width', (
      tester,
    ) async {
      useWindow(tester, const Size(1280, 800));
      await pumpHome(tester);

      final row = tester.getRect(_row('Chat 0'));
      expect(row.width, AppSizes.contentMaxWidth);
      expect(row.center.dx, closeTo(640, 1));
    });

    for (final size in overflowSizes) {
      testWidgets('the FAB keeps to the column edge at $size', (tester) async {
        useWindow(tester, size);
        await pumpHome(tester);

        final column = tester.getRect(_row('Chat 0'));
        final fab = tester.getRect(find.byType(FloatingActionButton));
        // Same 16dp margin from the column as from the window on a phone.
        expect(column.right - fab.right, closeTo(16, 1));
        expect(fab.left, greaterThan(column.left));
      });
    }

    for (final size in overflowSizes) {
      testWidgets('the bar title lines up with the rows at $size', (
        tester,
      ) async {
        useWindow(tester, size);
        await pumpHome(tester);

        final title = tester.getTopLeft(find.text(HomeScreen.title));
        final rowText = tester.getTopLeft(find.text('Chat 0'));
        expect(title.dx, closeTo(rowText.dx, 1));
        final account = tester.getRect(
          find.byTooltip(HomeScreen.profileTooltip),
        );
        final menu = tester.getRect(
          find.byTooltip(HomeScreen.moreOptions).first,
        );
        expect(account.right, closeTo(menu.right, 1));
      });
    }

    testWidgets('reduced motion: content without waiting for animations', (
      tester,
    ) async {
      await pumpHome(tester, reduceMotion: true, settle: false);
      await tester.pump();
      await tester.pump();

      expect(find.text('Chat 0'), findsOneWidget);
      expect(
        find.byType(FadeTransition).evaluate().every((e) {
          final fade = e.widget as FadeTransition;
          return fade.opacity.value == 1 || fade.opacity.value == 0;
        }),
        isTrue,
      );
    });

    testWidgets('the FAB shrinks while scrolling down', (tester) async {
      await pumpHome(tester, items: sampleConversations(40));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, -50));
        await tester.pump();
      }
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .isExtended,
        isFalse,
      );
      for (var i = 0; i < 3; i++) {
        await gesture.moveBy(const Offset(0, 30));
        await tester.pump();
      }
      await gesture.up();
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .isExtended,
        isTrue,
      );
    });

    testWidgets('the FAB stays shrunk after a small jitter back up', (
      tester,
    ) async {
      // On a device, the end of a fling can report a few pixels of upward
      // drag; that alone must not bring the label back.
      await pumpHome(tester, items: sampleConversations(40));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, -50));
        await tester.pump();
      }
      await gesture.moveBy(const Offset(0, 3));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      // Many separate small drags back up do not add up to a reveal: each
      // drag starts the count again.
      for (var i = 0; i < 8; i++) {
        final jitter = await tester.startGesture(
          tester.getCenter(find.byType(ListView)),
        );
        await jitter.moveBy(const Offset(0, 20));
        await tester.pump();
        await jitter.moveBy(const Offset(0, 6));
        await tester.pump();
        await jitter.up();
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .isExtended,
        isFalse,
      );

      // The list moving without a drag (rows replaced, a footer shrinking)
      // does not count as the user scrolling back up either.
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(position.pixels - 120);
      await tester.pump();
      expect(
        tester
            .widget<FloatingActionButton>(find.byType(FloatingActionButton))
            .isExtended,
        isFalse,
      );
    });

    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        for (final dark in [false, true]) {
          final variant = '$size, text x$scale, ${dark ? 'dark' : 'light'}';
          testWidgets('fits: rows with long titles at $variant', (
            tester,
          ) async {
            useWindow(tester, size);
            await pumpHome(
              tester,
              textScale: scale,
              dark: dark,
              items: [
                for (final (i, title) in [longTitle, longWord, 'Short'].indexed)
                  Conversation(
                    id: 'c$i',
                    title: title,
                    createdAt: testNow,
                    updatedAt: testNow.subtract(Duration(days: i * 3)),
                  ),
              ],
            );
            expect(tester.takeException(), isNull);

            await _openMenu(tester, 'Short', 'Rename');
            await tester.enterText(
              find.descendant(
                of: find.byType(Dialog),
                matching: find.byType(TextField),
              ),
              '',
            );
            await tester.tap(_dialogConfirm);
            await tester.pump();
            expect(tester.takeException(), isNull);
          });

          testWidgets('fits: empty and error states at $variant', (
            tester,
          ) async {
            useWindow(tester, size);
            await pumpHome(tester, textScale: scale, dark: dark, items: []);
            expect(tester.takeException(), isNull);
            expect(find.text(HomeScreen.emptyTitle), findsOneWidget);

            await pumpHome(
              tester,
              textScale: scale,
              dark: dark,
              setUp: (r) => r.onList = (_, _) async => throw _offline,
            );
            expect(tester.takeException(), isNull);
            expect(find.text(HomeScreen.errorTitle), findsOneWidget);
          });
        }
      }
    }
  });

  group('account', () {
    Future<AppHarness> pumpApp(WidgetTester tester) async {
      final app = AppHarness(
        storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
        conversations: FakeConversationRemoteDataSource(sampleConversations(3)),
      );
      await app.pump(tester);
      return app;
    }

    testWidgets('Profile (from the app bar) shows who is signed in and logs '
        'out', (tester) async {
      final app = await pumpApp(tester);

      await tester.tap(find.byTooltip(HomeScreen.profileTooltip));
      await AppHarness.settle(tester);
      expect(find.text('Omar'), findsOneWidget);
      // Shown with break hints after '@' and '.', read as the plain address.
      expect(find.text(breakableEmail('omar@example.com')), findsOneWidget);
      expect(find.bySemanticsLabel('omar@example.com'), findsOneWidget);

      await tester.tap(find.text(ProfileScreen.logOut));
      await AppHarness.settle(tester);

      expect(app.remote.logoutCalls, ['R1']);
      expect(app.storage.refreshToken, isNull);
      expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
      expect(
        find.text('Your session has ended. Please log in again.'),
        findsNothing,
      );
    });

    testWidgets('logging out still works when the server is unreachable', (
      tester,
    ) async {
      final app = await pumpApp(tester);
      app.remote.onLogout = (_) async => throw _offline;

      await tester.tap(find.byTooltip(HomeScreen.profileTooltip));
      await AppHarness.settle(tester);
      await tester.tap(find.text(ProfileScreen.logOut));
      await AppHarness.settle(tester);

      expect(app.storage.refreshToken, isNull);
      expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    });
  });

  test('every Home text is plain: no exclamation marks', () {
    for (final text in [
      HomeScreen.emptyTitle,
      HomeScreen.emptyMessage,
      HomeScreen.errorTitle,
      HomeScreen.errorMessage,
      HomeScreen.endLabel,
    ]) {
      expect(text, isNot(contains('!')));
    }
  });
}
