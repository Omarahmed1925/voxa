import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_dialog.dart';

import '../helpers/widget_harness.dart';

String? _validateTitle(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return "Title can't be empty";
  if (trimmed.runes.length > 100) return 'Up to 100 characters';
  return null;
}

/// Opens a dialog from a button and records what it resolved to.
class _Opener<T> extends StatelessWidget {
  const _Opener(this.open, this.results);

  final Future<T> Function(BuildContext context) open;
  final List<T> results;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () async => results.add(await open(context)),
      child: const Text('open'),
    ),
  );
}

Future<void> _open(
  WidgetTester tester,
  Widget opener, {
  double textScale = 1.0,
  bool reduceMotion = false,
  bool dark = false,
}) async {
  await pumpThemed(
    tester,
    opener,
    textScale: textScale,
    reduceMotion: reduceMotion,
    dark: dark,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<bool> _delete(BuildContext c) => AppDialog.destructive(
  c,
  title: 'Delete conversation?',
  message: 'This permanently deletes the conversation and its messages.',
  confirmLabel: 'Delete',
);

void main() {
  testWidgets('confirm: a custom dismiss label replaces Cancel', (
    tester,
  ) async {
    final results = <bool>[];
    await _open(
      tester,
      _Opener<bool>(
        (c) => AppDialog.confirm(
          c,
          title: 'Talk to Voxa',
          message: 'Your device will ask for permission next.',
          confirmLabel: 'Continue',
          dismissLabel: 'Not now',
        ),
        results,
      ),
    );
    expect(find.text(AppDialog.cancelLabel), findsNothing);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(results, [false]);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('keeps 24dp insets at text x$scale', (tester) async {
      await _open(tester, const _Opener(_delete, <bool>[]), textScale: scale);

      final dialog = tester.getRect(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first,
      );
      final title = tester.getRect(find.text('Delete conversation?'));
      final body = tester.getRect(
        find.text(
          'This permanently deletes the conversation and its messages.',
        ),
      );
      expect(title.left - dialog.left, closeTo(AppSpacing.xl, 0.5));
      expect(title.top - dialog.top, closeTo(AppSpacing.xl, 0.5));
      expect(body.left - dialog.left, closeTo(AppSpacing.xl, 0.5));
      // At large text the actions stack (Delete on top), so measure the
      // lowest one.
      final lowest = [
        tester.getRect(find.widgetWithText(FilledButton, 'Delete')).bottom,
        tester.getRect(find.widgetWithText(TextButton, 'Cancel')).bottom,
      ].reduce((a, b) => a > b ? a : b);
      expect(dialog.bottom - lowest, closeTo(AppSpacing.xl, 0.5));
    });
  }

  group('destructive confirm', () {
    testWidgets('names the action; Delete is destructive, Cancel is text', (
      tester,
    ) async {
      await _open(tester, const _Opener(_delete, <bool>[]));

      expect(find.text('Delete conversation?'), findsOneWidget);
      expect(
        find.text(
          'This permanently deletes the conversation and its messages.',
        ),
        findsOneWidget,
      );
      final delete = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Delete'),
      );
      expect(
        delete.style?.backgroundColor?.resolve({}),
        AppTheme.light.colorScheme.error,
      );
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      // Cancel comes first (leading), the verb last (trailing).
      expect(
        tester.getCenter(find.text('Cancel')).dx,
        lessThan(tester.getCenter(find.text('Delete')).dx),
      );
    });

    testWidgets('Delete resolves true', (tester) async {
      final results = <bool>[];
      await _open(tester, _Opener(_delete, results));

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(results, [true]);
      expect(find.text('Delete conversation?'), findsNothing);
    });

    testWidgets('Cancel and tapping outside resolve false', (tester) async {
      final results = <bool>[];
      await _open(tester, _Opener(_delete, results));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(results, [false, false]);
    });
  });

  testWidgets('confirm uses the primary style', (tester) async {
    final results = <bool>[];
    await _open(
      tester,
      _Opener(
        (c) => AppDialog.confirm(
          c,
          title: 'Log out?',
          message: 'Your conversations stay saved.',
          confirmLabel: 'Log out',
        ),
        results,
      ),
    );

    final button = tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Log out'),
    );
    expect(button.variant, AppButtonVariant.primary);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  group('input dialog (inline validation)', () {
    Future<String?> rename(
      BuildContext c, {
      InputSubmitter? onSubmit,
      String initial = 'Trip to Lisbon',
    }) => AppDialog.input(
      c,
      title: 'Rename conversation',
      label: 'Title',
      confirmLabel: 'Rename',
      initialValue: initial,
      validator: _validateTitle,
      onSubmit: onSubmit,
    );

    testWidgets('prefilled, fully selected and focused', (tester) async {
      await _open(tester, _Opener(rename, <String?>[]));

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Trip to Lisbon');
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 14),
      );
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('no error on an untouched field, even after edits', (
      tester,
    ) async {
      await _open(tester, _Opener(rename, <String?>[]));

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      expect(find.text("Title can't be empty"), findsNothing);
    });

    testWidgets('submit validates, keeps the dialog open and the focus; '
        'then validates live', (tester) async {
      final results = <String?>[];
      await _open(tester, _Opener(rename, results));

      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Rename'));
      await tester.pump();

      expect(find.text("Title can't be empty"), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('Rename conversation'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );

      await tester.enterText(find.byType(TextField), 'x' * 101);
      await tester.pump();
      expect(find.text('Up to 100 characters'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Lisbon');
      await tester.pump();
      expect(find.text('Up to 100 characters'), findsNothing);
      expect(results, isEmpty);
    });

    testWidgets('a server rejection shows on the field; the dialog stays', (
      tester,
    ) async {
      final results = <String?>[];
      await _open(
        tester,
        _Opener(
          (c) => rename(c, onSubmit: (_) async => 'Up to 100 characters'),
          results,
        ),
      );

      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();

      expect(find.text('Up to 100 characters'), findsOneWidget);
      expect(find.text('Rename conversation'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('success resolves with the value; Cancel resolves null', (
      tester,
    ) async {
      final submitted = <String>[];
      final results = <String?>[];
      await _open(
        tester,
        _Opener((c) {
          return rename(
            c,
            onSubmit: (v) async {
              submitted.add(v);
              return null;
            },
          );
        }, results),
      );
      await tester.enterText(find.byType(TextField), 'Weekly plan');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(submitted, ['Weekly plan']);
      expect(results, ['Weekly plan', null]);
    });

    testWidgets('the error is announced to screen readers', (tester) async {
      final announced = <Object?>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
            message,
          ) async {
            final map = message! as Map<Object?, Object?>;
            if (map['type'] == 'announce') {
              announced.add((map['data']! as Map<Object?, Object?>)['message']);
            }
            return null;
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility,
              null,
            ),
      );
      await _open(tester, _Opener(rename, <String?>[]));
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Rename'));
      await tester.pump();

      expect(announced, ["Title can't be empty"]);
    });
  });

  testWidgets('reduced motion: the dialog is there on the next frame', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      const _Opener(_delete, <bool>[]),
      reduceMotion: true,
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();

    final fades = tester.widgetList<FadeTransition>(
      find.ancestor(
        of: find.text('Delete conversation?'),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fades.every((f) => f.opacity.value == 1), isTrue);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets(
          'dialogs fit at $size, text x$scale, ${dark ? 'dark' : 'light'}',
          (tester) async {
            useWindow(tester, size);
            await _open(
              tester,
              _Opener(
                (c) => AppDialog.input(
                  c,
                  title: longTitle,
                  label: 'Title',
                  confirmLabel: 'Rename',
                  initialValue: longWord,
                  validator: _validateTitle,
                ),
                <String?>[],
              ),
              textScale: scale,
              dark: dark,
            );
            await tester.enterText(find.byType(TextField), '');
            await tester.tap(find.text('Rename'));
            await tester.pump();

            expect(tester.takeException(), isNull);
            expect(find.text("Title can't be empty"), findsOneWidget);
          },
        );
      }
    }
  }
}
