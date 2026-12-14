import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/presentation/report/report_sheet.dart';
import 'package:voxa/presentation/report/reported_notice.dart';

import '../helpers/assistant_harness.dart';
import '../helpers/chat_fakes.dart';
import '../helpers/report_fakes.dart';
import '../helpers/widget_harness.dart';

late FakeReportRepo reports;

/// The Assistant with two messages (m0 user, m1 assistant reply) and a fake
/// report API.
Future<void> pumpReportable(
  WidgetTester tester, {
  double textScale = 1.0,
  bool dark = false,
  void Function(FakeChatRemoteDataSource remote)? setUp,
}) async {
  reports = FakeReportRepo();
  await pumpAssistant(
    tester,
    messages: 2,
    textScale: textScale,
    dark: dark,
    setUp: setUp,
    overrides: [reportRepoProvider.overrideWithValue(reports)],
  );
}

Future<void> openSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip(ReportButton.reportReply));
  await settleAssistant(tester);
}

Finder get sendButton => find.text(ReportSheet.send);

/// Taps [finder] inside the sheet, scrolling it into view first (the sheet
/// scrolls on short windows).
Future<void> tapInSheet(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> settleSheet(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('only assistant replies have a 48dp "Report reply" button', (
    tester,
  ) async {
    await pumpReportable(tester);

    final button = find.byTooltip(ReportButton.reportReply);
    expect(button, findsOneWidget);
    final size = tester.getSize(button);
    expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    // Beside the reply (Message 1), not under the user's message.
    expect(
      tester.getCenter(button).dy,
      closeTo(tester.getBottomRight(find.text('Message 1')).dy, 48),
    );
  });

  testWidgets('round 2: the flag is 24dp and meets 3:1 on the dark ground', (
    tester,
  ) async {
    await pumpReportable(tester, dark: true);
    final button = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.outlined_flag).first,
        matching: find.byType(IconButton),
      ),
    );
    expect(button.iconSize, AppSizes.iconMd);
    final context = tester.element(find.byIcon(Icons.outlined_flag).first);
    final scheme = Theme.of(context).colorScheme;
    expect(scheme.brightness, Brightness.dark);
    expect(_contrast(button.color!, scheme.surface), greaterThanOrEqualTo(3));
  });

  testWidgets('success: reason + note are sent, a toast confirms, the reply '
      'is hidden behind a notice and "Show" brings it back', (tester) async {
    await pumpReportable(tester);
    await openSheet(tester);

    expect(find.text(ReportSheet.title(const ReportedMessage('m1'))), findsOne);
    // Send stays disabled until a reason is chosen.
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);
    expect(reports.calls, isEmpty);

    await tapInSheet(tester, find.text(ReportReason.offensive.label));
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.enterText(find.byType(TextField).last, '  rude words  ');
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);

    expect(reports.calls, hasLength(1));
    final call = reports.calls.single;
    expect(call.target, isA<ReportedMessage>());
    expect(call.target.id, 'm1');
    expect(call.reason, ReportReason.offensive);
    expect(call.note, 'rude words');
    expect(find.text(ReportSheet.title(call.target)), findsNothing);
    expect(
      find.text(ReportSheet.thanks(const ReportedMessage('m1'))),
      findsOne,
    );
    expect(find.text(ReportedNotice.replyHidden), findsOne);
    expect(find.text('Message 1'), findsNothing);
    expect(find.byTooltip(ReportButton.reportReply), findsNothing);

    await tester.tap(find.text(ReportedNotice.show));
    await settleAssistant(tester);
    expect(find.text('Message 1'), findsOne);
    // Already reported: no second report button.
    expect(find.byTooltip(ReportButton.reportReply), findsNothing);
  });

  testWidgets('error: the sheet stays with a banner and "Try again", which '
      'sends again', (tester) async {
    await pumpReportable(tester);
    reports.onReport = (attempt) async {
      if (attempt == 1) {
        throw const NetworkException(message: 'offline');
      }
      return const ReportOutcome(alreadyReported: false);
    };
    await openSheet(tester);
    await tapInSheet(tester, find.text(ReportReason.misleading.label));
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);

    expect(find.text(ReportSheet.failed), findsOne);
    expect(find.text(ReportSheet.tryAgain), findsOne);
    expect(find.text(ReportedNotice.replyHidden), findsNothing);

    await tapInSheet(tester, find.text(ReportSheet.tryAgain));
    await settleSheet(tester);
    expect(reports.calls, hasLength(2));
    expect(find.text(ReportSheet.failed), findsNothing);
    expect(find.text(ReportedNotice.replyHidden), findsOne);
  });

  testWidgets('duplicate: the server kept an earlier report; it says so and '
      'hides the reply', (tester) async {
    await pumpReportable(tester);
    reports.onReport = (_) async => const ReportOutcome(alreadyReported: true);
    await openSheet(tester);
    await tapInSheet(tester, find.text(ReportReason.other.label));
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);

    expect(find.text(ReportSheet.alreadyReported), findsOne);
    expect(find.text(ReportedNotice.replyHidden), findsOne);
  });

  testWidgets('too many reports: the limit message, the reply stays', (
    tester,
  ) async {
    await pumpReportable(tester);
    reports.onReport = (_) async => throw const ServerException(
      message: 'Too many attempts.',
      statusCode: 429,
      code: ApiErrorCodes.rateLimited,
      retryAfterSeconds: 600,
    );
    await openSheet(tester);
    await tapInSheet(tester, find.text(ReportReason.sexual.label));
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);

    expect(find.text(ReportSheet.tooMany), findsOne);
    expect(find.text('Message 1'), findsWidgets);
  });

  testWidgets('a 400 says the note is the problem, not the connection', (
    tester,
  ) async {
    await pumpReportable(tester);
    reports.onReport = (_) async => throw const ServerException(
      message: 'Some details are not valid.',
      statusCode: 400,
      code: ApiErrorCodes.validationError,
    );
    await openSheet(tester);
    await tapInSheet(tester, find.text(ReportReason.other.label));
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);
    expect(find.text(ReportSheet.invalid), findsOne);
    expect(find.text(ReportSheet.failed), findsNothing);
  });

  test('the note limit counts code points like the server', () {
    const limit = CodePointLimitFormatter(5);
    TextEditingValue edit(String old, String next) => limit.formatEditUpdate(
      TextEditingValue(text: old),
      TextEditingValue(text: next),
    );
    // A family emoji is one character on screen but 7 code points.
    const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';
    expect(family.runes.length, 7);
    expect(edit('', family).text, '');
    expect(edit('abcd', 'abcde').text, 'abcde');
    expect(edit('abcde', 'abcdef').text, 'abcde');
    // A paste that would go over the limit is refused whole.
    expect(edit('', 'abcdefgh').text, '');
  });

  testWidgets('a reply the server marks reported opens hidden', (tester) async {
    await pumpReportable(
      tester,
      setUp: (remote) =>
          remote.stored[1] = remote.stored[1].copyWith(reported: true),
    );

    expect(find.text(ReportedNotice.replyHidden), findsOne);
    expect(find.text('Message 1'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(ReportedNotice.replyHidden)), findsOne);
  });

  testWidgets('an image reply has "Report image" and reports its message', (
    tester,
  ) async {
    await pumpReportable(
      tester,
      setUp: (remote) => remote.stored[1] = Message(
        id: 'm1',
        role: MessageRole.assistant,
        content: 'a fox',
        createdAt: chatT0,
        type: MessageType.image,
        imageUrl: '/api/v1/images/3f1c9a52-7d0e-4b6a-9c21-5e8f0a1b2c3d',
      ),
    );
    await tester.tap(find.byTooltip(ReportButton.reportImage));
    await settleAssistant(tester);
    expect(
      find.text(ReportSheet.title(const ReportedMessage('m1', isImage: true))),
      findsOne,
    );
    await tapInSheet(tester, find.text(ReportReason.violent.label));
    await tapInSheet(tester, sendButton);
    await settleSheet(tester);

    expect(reports.calls.single.target.id, 'm1');
    expect(find.text(ReportedNotice.imageHidden), findsOne);
  });

  group('the sheet fits (visual-review.md §4)', () {
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        for (final dark in [false, true]) {
          testWidgets('at $size, text x$scale, ${dark ? 'dark' : 'light'}', (
            tester,
          ) async {
            useWindow(tester, size);
            await pumpReportable(tester, textScale: scale, dark: dark);
            await openSheet(tester);
            await tapInSheet(tester, find.text(ReportReason.other.label));
            await settleSheet(tester);
            expect(tester.takeException(), isNull);
            // The send button is reachable (the sheet scrolls).
            await tester.ensureVisible(sendButton);
            await settleSheet(tester);
            expect(sendButton.hitTestable(), findsOne);
          });
        }
      }
    }
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
