import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_list_row.dart';

import '../helpers/widget_harness.dart';

const _rename = CustomSemanticsAction(label: 'Rename');

Widget _row({String title = 'Trip to Lisbon', VoidCallback? onRename}) =>
    ListView(
      children: [
        AppListRow(
          title: title,
          meta: 'Yesterday',
          onTap: () {},
          trailing: AppIconButton(
            icon: Icons.more_vert_outlined,
            tooltip: 'More options',
            onPressed: () {},
          ),
          semanticActions: {_rename: onRename ?? () {}},
        ),
      ],
    );

void main() {
  testWidgets('title and meta side by side; 56dp row', (tester) async {
    await pumpThemed(tester, _row());

    final title = tester.getCenter(find.text('Trip to Lisbon'));
    final meta = tester.getCenter(find.text('Yesterday'));
    expect(meta.dy, closeTo(title.dy, 2));
    expect(meta.dx, greaterThan(title.dx));
    expect(
      tester.getSize(find.byType(AppListRow)).height,
      AppSizes.rowMinHeight,
    );
  });

  testWidgets('at large text the meta stacks under the title', (tester) async {
    await pumpThemed(tester, _row(), textScale: 2.0);

    final title = tester.getRect(find.text('Trip to Lisbon'));
    final meta = tester.getRect(find.text('Yesterday'));
    expect(meta.top, greaterThanOrEqualTo(title.bottom));
  });

  testWidgets('a long title is one line with an ellipsis', (tester) async {
    await pumpThemed(tester, _row(title: longTitle));

    final text = tester.widget<Text>(find.text(longTitle));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('custom semantics actions reach screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    var renamed = 0;
    await pumpThemed(tester, _row(onRename: () => renamed++));

    final node = tester.getSemantics(find.byType(AppListRow));
    expect(
      node.getSemanticsData().customSemanticsActionIds,
      contains(CustomSemanticsAction.getIdentifier(_rename)),
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.customAction,
        viewId: tester.view.viewId,
        nodeId: node.id,
        arguments: CustomSemanticsAction.getIdentifier(_rename),
      ),
    );
    expect(renamed, 1);
    semantics.dispose();
  });

  testWidgets('skeleton rows use the same anatomy and one label', (
    tester,
  ) async {
    await pumpThemed(tester, const AppListRowSkeleton(count: 3));

    expect(find.byType(AppListRow), findsNWidgets(3));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.bySemanticsLabel('Shorter placeholder'), findsNothing);
  });

  testWidgets('section header is a quiet, sentence-case header', (
    tester,
  ) async {
    await pumpThemed(tester, const AppSectionHeader('Previous 7 days'));

    expect(find.text('Previous 7 days'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Previous 7 days')),
      isSemantics(isHeader: true),
    );
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets(
          'rows fit at $size, text x$scale, ${dark ? 'dark' : 'light'}',
          (tester) async {
            useWindow(tester, size);
            await pumpThemed(
              tester,
              ListView(
                children: [
                  const AppSectionHeader('Today'),
                  AppListRow(title: longTitle, meta: 'Yesterday'),
                  AppListRow(
                    title: longWord,
                    meta: '10:42',
                    trailing: AppIconButton(
                      icon: Icons.more_vert_outlined,
                      tooltip: 'More options',
                      onPressed: () {},
                    ),
                  ),
                  const AppListRowSkeleton(count: 2),
                ],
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
