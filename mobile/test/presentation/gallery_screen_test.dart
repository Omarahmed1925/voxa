import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/router/app_router.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/presentation/report/report_sheet.dart';
import 'package:voxa/presentation/images/image_viewer.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/screens/gallery_screen.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/widgets/api_image.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/widgets/paginated_list_footer.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fakes.dart';
import '../helpers/report_fakes.dart';
import '../helpers/widget_harness.dart';

late FakeImageRemoteDataSource remote;
late FakeConversationRemoteDataSource conversations;
late FakeImages images;
late GoRouter router;

List<GalleryImage> _many(int n) => [
  for (var i = 0; i < n; i++) galleryImage(i),
];

/// The Gallery behind a router (Home below it, chats beside it), with fake
/// images, flags and conversations.
Future<void> pumpGallery(
  WidgetTester tester, {
  List<GalleryImage>? items,
  bool? enabled = true,
  ui.Image? image,
  double textScale = 1.0,
  bool dark = false,
  bool settle = true,
  void Function(FakeImageRemoteDataSource remote)? setUp,
  List<Override> overrides = const [],
}) async {
  remote = FakeImageRemoteDataSource(images: items ?? _many(4));
  setUp?.call(remote);
  conversations = FakeConversationRemoteDataSource();
  images = FakeImages(image: image);
  final container = ProviderContainer(
    overrides: [
      ...overrides,
      ...remote.overrides,
      conversationRemoteDataSourceProvider.overrideWithValue(conversations),
      tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
      ...images.overrides,
      fixedFlags(enabled),
    ],
  );
  addTearDown(container.dispose);
  router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: AppRoutes.gallery,
        builder: (_, _) => const GalleryScreen(),
      ),
      GoRoute(
        path: AppRoutes.chat,
        builder: (_, state) =>
            Scaffold(body: Text('chat ${state.pathParameters['id']}')),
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
    wrap: (app) => UncontrolledProviderScope(container: container, child: app),
  );
  unawaited(router.push(AppRoutes.gallery));
  if (settle) await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(AppMotion.tokens.short);
  }
}

void main() {
  late ui.Image solid;

  setUpAll(() async {
    solid = await createTestImage(width: 8, height: 8);
  });

  testWidgets('skeleton grid while the first page loads (no spinner)', (
    tester,
  ) async {
    final gate = Completer<GalleryPage>();
    await pumpGallery(tester, setUp: (r) => r.onPage = (_) => gate.future);
    expect(find.bySemanticsLabel(GalleryScreen.loadingLabel), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    gate.complete(GalleryPage(items: _many(2), hasMore: false));
    await _settle(tester);
    expect(find.bySemanticsLabel(GalleryScreen.loadingLabel), findsNothing);
  });

  testWidgets('grid: 2 columns on a phone, more on a wide window; tiles '
      'carry the prompt', (tester) async {
    useWindow(tester, const Size(360, 720));
    await pumpGallery(tester, image: solid);
    final first = tester.getTopLeft(find.byType(ApiImage).at(0));
    final second = tester.getTopLeft(find.byType(ApiImage).at(1));
    final third = tester.getTopLeft(find.byType(ApiImage).at(2));
    expect(second.dy, first.dy);
    expect(third.dy, greaterThan(first.dy), reason: '2 columns');
    expect(
      find.bySemanticsLabel('Generated image: ${galleryImage(0).prompt}'),
      findsOneWidget,
    );

    useWindow(tester, const Size(800, 600));
    await pumpGallery(tester, image: solid);
    final row = tester.getTopLeft(find.byType(ApiImage).at(0)).dy;
    final perRow = [
      for (var i = 0; i < 4; i++)
        tester.getTopLeft(find.byType(ApiImage).at(i)),
    ].where((o) => o.dy == row).length;
    expect(perRow, greaterThanOrEqualTo(3));
  });

  testWidgets('tap opens the viewer; "Go to conversation" opens the chat', (
    tester,
  ) async {
    await pumpGallery(tester, image: solid);
    await tester.tap(find.byType(ApiImage).first);
    await _settle(tester);
    expect(find.byType(ImageViewer), findsOneWidget);
    await tester.tap(find.text(ImageViewer.openConversationLabel));
    await _settle(tester);
    expect(find.byType(ImageViewer), findsNothing);
    expect(find.text('chat c1'), findsOneWidget);
  });

  group('spec 010 reports', () {
    late FakeReportRepo reports;

    Future<void> pumpWithReports(
      WidgetTester tester, {
      List<GalleryImage>? items,
    }) async {
      reports = FakeReportRepo();
      await pumpGallery(
        tester,
        image: solid,
        items: items,
        overrides: [reportRepoProvider.overrideWithValue(reports)],
      );
    }

    Future<void> sendReport(WidgetTester tester, ReportReason reason) async {
      await tester.ensureVisible(find.text(reason.label));
      await tester.tap(find.text(reason.label));
      await tester.pump();
      await tester.ensureVisible(find.text(ReportSheet.send));
      await tester.tap(find.text(ReportSheet.send));
      await _settle(tester);
    }

    testWidgets('a reported image is a hidden tile; tapping it still opens '
        'the viewer, without a second report button', (tester) async {
      await pumpWithReports(
        tester,
        items: [galleryImage(0).copyWith(reported: true), galleryImage(1)],
      );
      expect(find.text(GalleryScreen.hiddenTile), findsOne);
      expect(find.text(GalleryScreen.hiddenTileTap), findsOne);
      expect(find.bySemanticsLabel(GalleryScreen.hiddenTileLabel), findsOne);
      expect(find.byType(ApiImage), findsOne);

      await tester.tap(find.text(GalleryScreen.hiddenTile));
      await _settle(tester);
      expect(find.byType(ImageViewer), findsOne);
      expect(find.byTooltip(ReportButton.reportImage), findsNothing);
    });

    testWidgets('touch and hold a tile: report sheet, then the tile hides', (
      tester,
    ) async {
      await pumpWithReports(tester);
      await tester.longPress(find.byType(ApiImage).first);
      await _settle(tester);
      expect(find.text(ReportSheet.title(const ReportedImage('x'))), findsOne);

      await sendReport(tester, ReportReason.sexual);
      final call = reports.calls.single;
      expect(call.target, isA<ReportedImage>());
      expect(call.target.id, galleryImage(0).id);
      expect(call.reason, ReportReason.sexual);
      expect(find.text(GalleryScreen.hiddenTile), findsOne);
    });

    testWidgets('the viewer\'s "Report image" reports, closes the viewer and '
        'the tile hides', (tester) async {
      await pumpWithReports(tester);
      await tester.tap(find.byType(ApiImage).first);
      await _settle(tester);
      final button = find.byTooltip(ReportButton.reportImage);
      expect(button, findsOne);
      expect(
        tester.getSize(button).width,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      await tester.tap(button);
      await _settle(tester);

      await sendReport(tester, ReportReason.offensive);
      expect(reports.calls, hasLength(1));
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.text(GalleryScreen.hiddenTile), findsOne);
    });

    testWidgets('screen readers get a "Report image" action on each tile', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpWithReports(tester);
      final node = tester.getSemantics(
        find.bySemanticsLabel(RegExp(galleryImage(0).prompt)).first,
      );
      expect(node.getSemanticsData().customSemanticsActionIds, isNotEmpty);
      handle.dispose();
    });
  });

  testWidgets('empty with the flag on: "No images yet" and "Start a chat" '
      'opens a new chat', (tester) async {
    await pumpGallery(tester, items: const []);
    expect(find.text(GalleryScreen.emptyTitle), findsOneWidget);
    expect(find.text(GalleryScreen.disabledTitle), findsNothing);
    await tester.tap(find.text(GalleryScreen.startChat));
    await _settle(tester);
    expect(conversations.createCalls, 1);
    expect(find.text('chat new-0'), findsOneWidget);
  });

  testWidgets('flag off and empty: "coming soon", no action, no spinner, no '
      'error styling', (tester) async {
    await pumpGallery(tester, items: const [], enabled: false);
    expect(find.text(GalleryScreen.disabledTitle), findsOneWidget);
    expect(find.text(GalleryScreen.disabledMessage), findsOneWidget);
    expect(find.text(GalleryScreen.startChat), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final view = tester.widget<StateView>(find.byType(StateView));
    expect(view.isError, isFalse);
    expect(view.onAction, isNull);
  });

  testWidgets('flag off, dark: the second line is full-opacity '
      'onSurfaceVariant at body size, well above 4.5:1 (round 2)', (
    tester,
  ) async {
    await pumpGallery(tester, items: const [], enabled: false, dark: true);
    final message = find.text(GalleryScreen.disabledMessage);
    final theme = Theme.of(tester.element(message));
    final style = tester.widget<Text>(message).style!;
    expect(style.color, theme.colorScheme.onSurfaceVariant);
    expect(style.color!.a, 1.0);
    expect(style.fontSize, theme.textTheme.bodyMedium!.fontSize);
    final ratio = _contrast(style.color!, theme.colorScheme.surface);
    expect(ratio, greaterThan(4.5));
  });

  testWidgets('flag off with images: they stay viewable (AC26)', (
    tester,
  ) async {
    await pumpGallery(tester, enabled: false, image: solid);
    expect(find.byType(ApiImage), findsNWidgets(4));
    expect(find.text(GalleryScreen.disabledTitle), findsNothing);
  });

  testWidgets('flags still loading and empty: the skeleton, never a flash of '
      '"coming soon"', (tester) async {
    await pumpGallery(tester, items: const [], enabled: null);
    expect(find.text(GalleryScreen.disabledTitle), findsNothing);
    expect(find.text(GalleryScreen.emptyTitle), findsNothing);
    expect(find.byType(AppSkeleton), findsNothing);
    expect(find.bySemanticsLabel(GalleryScreen.loadingLabel), findsOneWidget);
  });

  testWidgets('first-page error: Retry loads', (tester) async {
    await pumpGallery(
      tester,
      setUp: (r) => r.onPage = (_) => Future.error(networkError),
    );
    expect(find.text(GalleryScreen.errorTitle), findsOneWidget);
    remote.onPage = null;
    await tester.tap(find.text(StateView.retryLabel));
    await _settle(tester);
    expect(find.byType(ApiImage), findsNWidgets(4));
  });

  testWidgets('a failed next page keeps the images; the footer retries', (
    tester,
  ) async {
    useWindow(tester, const Size(360, 640));
    await pumpGallery(
      tester,
      items: _many(40),
      image: solid,
      setUp: (r) => r.onPage = (before) => before == null
          ? Future.value(GalleryPage(items: _many(30), hasMore: true))
          : Future.error(networkError),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await _settle(tester);
    expect(find.text(PaginatedListFooter.defaultErrorMessage), findsOneWidget);
    remote.onPage = null;
    await tester.ensureVisible(find.text(StateView.retryLabel));
    await _settle(tester);
    await tester.tap(find.text(StateView.retryLabel));
    await _settle(tester);
    expect(find.text(PaginatedListFooter.defaultErrorMessage), findsNothing);
    expect(remote.pageCalls.last, imageId(29));
  });

  testWidgets('pull to refresh reloads the first page', (tester) async {
    await pumpGallery(tester, image: solid);
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await _settle(tester);
    await _settle(tester);
    expect(remote.pageCalls.where((b) => b == null).length, 2);
  });

  testWidgets('opening the Gallery asks for a failed flag read again (AC21)', (
    tester,
  ) async {
    await pumpGallery(tester);
    final element = tester.element(find.byType(GalleryScreen));
    final flags = ProviderScope.containerOf(
      element,
    ).read(featureFlagsProvider.notifier) as FixedFeatureFlags;
    expect(flags.ensureCalls, 1);
  });

  group('fits (visual-review.md §4)', () {
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        for (final dark in [false, true]) {
          testWidgets('grid, failed tiles, empty, coming soon, error at $size, '
              'text x$scale, ${dark ? 'dark' : 'light'}', (tester) async {
            useWindow(tester, size);
            await pumpGallery(
              tester,
              image: solid,
              textScale: scale,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
            await pumpGallery(tester, textScale: scale, dark: dark);
            expect(find.text(ApiImage.failedLabel), findsWidgets);
            expect(tester.takeException(), isNull);
            await pumpGallery(
              tester,
              items: const [],
              textScale: scale,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
            await pumpGallery(
              tester,
              items: const [],
              enabled: false,
              textScale: scale,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
            await pumpGallery(
              tester,
              textScale: scale,
              dark: dark,
              setUp: (r) => r.onPage = (_) => Future.error(networkError),
            );
            expect(find.text(GalleryScreen.errorTitle), findsOneWidget);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('Home and routing', () {
    test('/gallery is guarded like Home', () {
      expect(
        authRedirect(const Unauthenticated(), AppRoutes.gallery),
        AppRoutes.login,
      );
      expect(authRedirect(Authenticated(testUser), AppRoutes.gallery), isNull);
    });

    test('Home has the Gallery action label', () {
      expect(HomeScreen.galleryTooltip, 'Gallery');
    });
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
