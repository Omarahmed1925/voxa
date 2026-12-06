import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/dev/design_specimen_screen.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_toast.dart';

import '../helpers/widget_harness.dart';

/// The vertical list of the current specimen page.
Finder _pageScrollable() => find
    .descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Next section'));
  await tester.pump();
  await tester.pump(AppMotion.tokens.long);
}

void main() {
  testWidgets('walks through every section', (tester) async {
    await pumpThemed(
      tester,
      const DesignSpecimenScreen(),
      wrapInScaffold: false,
    );
    final sections = DesignSpecimenScreen.sections;

    for (var i = 0; i < sections.length; i++) {
      expect(find.text(sections[i]), findsOneWidget);
      expect(find.text('${i + 1} of ${sections.length}'), findsOneWidget);
      if (i < sections.length - 1) await _next(tester);
    }
  });

  testWidgets('opens a real dialog and a real toast', (tester) async {
    await pumpThemed(
      tester,
      const DesignSpecimenScreen(initialSection: 4),
      wrapInScaffold: false,
    );
    await tester.scrollUntilVisible(
      find.text('Open delete'),
      300,
      scrollable: _pageScrollable(),
    );
    await tester.tap(find.text('Open delete'));
    await tester.pump();
    await tester.pump(AppMotion.tokens.long);
    expect(find.byType(Dialog), findsWidgets);
    await tester.tap(find.text(AppDialog.cancelLabel).last);
    await tester.pump(AppMotion.tokens.long);

    await _next(tester);
    await tester.tap(find.text('Success'));
    await tester.pump(AppMotion.tokens.medium);
    expect(find.text('Conversation deleted'), findsOneWidget);
    AppToast.dismissAll();
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets('every section fits at $size, text x$scale, '
            '${dark ? 'dark' : 'light'}', (tester) async {
          useWindow(tester, size);
          for (var i = 0; i < DesignSpecimenScreen.sections.length; i++) {
            await pumpThemed(
              tester,
              DesignSpecimenScreen(initialSection: i),
              textScale: scale,
              dark: dark,
              wrapInScaffold: false,
            );
            await tester.pump(AppMotion.tokens.long);
            // Scroll the whole page so every row is laid out.
            final list = _pageScrollable();
            for (var s = 0; s < 12; s++) {
              await tester.drag(list, const Offset(0, -600));
              await tester.pump();
            }
            expect(
              tester.takeException(),
              isNull,
              reason: DesignSpecimenScreen.sections[i],
            );
          }
        });
      }
    }
  }
}
