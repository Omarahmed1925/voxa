import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/widgets/app_list_row.dart';
import 'package:voxa/widgets/paginated_list_footer.dart';

import '../helpers/widget_harness.dart';

void main() {
  testWidgets('loading: skeleton rows shaped like real rows, one label', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      PaginatedListFooter(status: FooterStatus.loading, onRetry: () {}),
    );

    expect(find.byType(AppListRowSkeleton), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppListRowSkeleton),
        matching: find.byType(AppListRow),
      ),
      findsNWidgets(AppSizes.footerSkeletonRows),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Loading more'), findsOneWidget);
  });

  testWidgets('error: one line and a Retry that works', (tester) async {
    var retries = 0;
    await pumpThemed(
      tester,
      PaginatedListFooter(status: FooterStatus.error, onRetry: () => retries++),
    );

    expect(find.text(PaginatedListFooter.defaultErrorMessage), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('end: nothing by default, or a quiet marker', (tester) async {
    await pumpThemed(
      tester,
      PaginatedListFooter(status: FooterStatus.end, onRetry: () {}),
    );
    expect(find.byType(Text), findsNothing);
    expect(find.byType(AppListRowSkeleton), findsNothing);

    await pumpThemed(
      tester,
      PaginatedListFooter(
        status: FooterStatus.end,
        onRetry: () {},
        endLabel: 'No more conversations',
      ),
    );
    expect(find.text('No more conversations'), findsOneWidget);
  });

  testWidgets('idle shows nothing', (tester) async {
    await pumpThemed(
      tester,
      PaginatedListFooter(status: FooterStatus.idle, onRetry: () {}),
    );
    expect(find.byType(Text), findsNothing);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      testWidgets('footer fits at $size, text x$scale', (tester) async {
        useWindow(tester, size);
        for (final status in FooterStatus.values) {
          await pumpThemed(
            tester,
            ListView(
              children: [
                PaginatedListFooter(
                  status: status,
                  onRetry: () {},
                  errorMessage: longTitle,
                  endLabel: longWord,
                ),
              ],
            ),
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: '$status');
        }
      });
    }
  }
}
