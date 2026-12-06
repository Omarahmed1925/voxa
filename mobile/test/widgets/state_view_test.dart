import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_list_row.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/widget_harness.dart';

Widget _switcher(AsyncValue<List<String>> value, {VoidCallback? onRetry}) =>
    AsyncStateSwitcher<List<String>>(
      value: value,
      loading: (_) => const AppListRowSkeleton(count: 3),
      data: (_, items) => Column(children: [for (final i in items) Text(i)]),
      isEmpty: (items) => items.isEmpty,
      empty: (_) => StateView.empty(
        icon: Icons.graphic_eq_outlined,
        title: 'Your conversations will appear here',
        actionLabel: 'New chat',
        onAction: () {},
      ),
      error: (_, _) => StateView.error(
        title: 'Unable to load conversations',
        onAction: onRetry ?? () {},
      ),
    );

void main() {
  testWidgets('empty state: icon, one line, one next step', (tester) async {
    var taps = 0;
    await pumpThemed(
      tester,
      StateView.empty(
        icon: Icons.graphic_eq_outlined,
        title: 'Your conversations will appear here',
        actionLabel: 'New chat',
        onAction: () => taps++,
      ),
    );

    expect(find.byIcon(Icons.graphic_eq_outlined), findsOneWidget);
    expect(find.text('Your conversations will appear here'), findsOneWidget);
    await tester.tap(find.text('New chat'));
    expect(taps, 1);
  });

  testWidgets('empty state can lead with a filled primary action', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      StateView.empty(
        icon: Icons.graphic_eq_outlined,
        title: 'Your conversations will appear here',
        actionLabel: 'New chat',
        onAction: () {},
        actionVariant: AppButtonVariant.primary,
      ),
    );

    expect(
      tester.widget<AppButton>(find.byType(AppButton)).variant,
      AppButtonVariant.primary,
    );
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('error state: Retry runs the action', (tester) async {
    var retries = 0;
    await pumpThemed(
      tester,
      StateView.error(
        title: 'Unable to load conversations',
        message: 'Check your connection and try again.',
        onAction: () => retries++,
      ),
    );

    await tester.tap(find.text(StateView.retryLabel));
    expect(retries, 1);
  });

  group('AsyncStateSwitcher', () {
    testWidgets('loading shows nothing for 200ms, then the skeleton', (
      tester,
    ) async {
      await pumpThemed(tester, _switcher(const AsyncLoading()));

      expect(find.byType(AppListRowSkeleton), findsNothing);
      await tester.pump(AppMotion.tokens.loadingDelay);
      expect(find.byType(AppListRowSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('data, empty and error each have their own view', (
      tester,
    ) async {
      await pumpThemed(tester, _switcher(const AsyncData(['Trip'])));
      await tester.pumpAndSettle();
      expect(find.text('Trip'), findsOneWidget);

      await pumpThemed(tester, _switcher(const AsyncData([])));
      await tester.pumpAndSettle();
      expect(find.text('Your conversations will appear here'), findsOneWidget);

      var retries = 0;
      await pumpThemed(
        tester,
        _switcher(
          AsyncError(Exception('raw'), StackTrace.empty),
          onRetry: () => retries++,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unable to load conversations'), findsOneWidget);
      expect(find.textContaining('raw'), findsNothing);
      await tester.tap(find.text(StateView.retryLabel));
      expect(retries, 1);
    });

    testWidgets('a refresh keeps the data on screen, also when it fails', (
      tester,
    ) async {
      var calls = 0;
      final pending = Completer<List<String>>();
      final provider = FutureProvider<List<String>>((ref) {
        calls++;
        return calls == 1 ? Future.value(['Trip']) : pending.future;
      });
      await pumpThemed(
        tester,
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) => _switcher(ref.watch(provider)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(AppMotion.tokens.medium);
      expect(find.text('Trip'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Consumer)),
      );
      container.invalidate(provider);
      await tester.pump();
      await tester.pump(AppMotion.tokens.loadingDelay);
      expect(container.read(provider).isRefreshing, isTrue);
      expect(find.text('Trip'), findsOneWidget);
      expect(find.byType(AppListRowSkeleton), findsNothing);

      pending.completeError(Exception('offline'));
      await tester.pump();
      await tester.pump(AppMotion.tokens.medium);
      expect(container.read(provider).hasError, isTrue);
      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('Unable to load conversations'), findsNothing);
    });

    testWidgets('switches with a fade of AppMotion.medium; instant when '
        'motion is reduced', (tester) async {
      await pumpThemed(tester, _switcher(const AsyncData(['Trip'])));
      expect(
        tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration,
        AppMotion.tokens.medium,
      );

      await pumpThemed(
        tester,
        _switcher(const AsyncData(['Trip'])),
        reduceMotion: true,
      );
      expect(
        tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration,
        Duration.zero,
      );
    });
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets(
          'states fit at $size, text x$scale, ${dark ? 'dark' : 'light'}',
          (tester) async {
            useWindow(tester, size);
            await pumpThemed(
              tester,
              StateView.error(
                title: longTitle,
                message: longWord,
                onAction: () {},
              ),
              textScale: scale,
              dark: dark,
            );
            expect(tester.takeException(), isNull);

            await pumpThemed(
              tester,
              StateView.empty(
                icon: Icons.graphic_eq_outlined,
                title: longWord,
                actionLabel: 'New chat',
                actionIcon: Icons.add,
                onAction: () {},
              ),
              textScale: scale,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
