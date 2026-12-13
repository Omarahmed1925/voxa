import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/util/breakable_email.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/presentation/screens/login_screen.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';
import '../helpers/image_fakes.dart';
import '../helpers/voice_fakes.dart';
import '../helpers/widget_harness.dart';

/// Spec 008 AC15, AC16, AC18, AC25, AC26: the Profile states, its layout at
/// 320 dp / tablet and 1.0 / 2.0 text, and Delete account.
void main() {
  late FakeImageRemoteDataSource usage;
  late FakeAuthRemoteDataSource auth;

  Future<ProviderContainer> pumpProfile(
    WidgetTester tester, {
    UsageCount chat = const UsageCount(used: 12, limit: 30),
    UsageCount image = const UsageCount(used: 1, limit: 5),
    bool imagesOn = true,
    Future<FeatureFlags> Function()? onUsage,
    double textScale = 1.0,
    bool dark = false,
  }) async {
    usage =
        FakeImageRemoteDataSource(
            flags: FeatureFlags(imageGenerationEnabled: imagesOn),
          )
          ..chat = chat
          ..image = image
          ..onFlags = onUsage;
    auth = FakeAuthRemoteDataSource();
    final container = ProviderContainer(
      overrides: [
        ...usage.overrides,
        authRemoteDataSourceProvider.overrideWithValue(auth),
        tokenStorageProvider.overrideWithValue(
          InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
        ),
        clockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 7, 21)),
        ...FakeImages().overrides,
        ...VoiceFakes().overrides,
      ],
    );
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).setAuthenticated(testUser);
    await pumpThemed(
      tester,
      const ProfileScreen(),
      wrapInScaffold: false,
      textScale: textScale,
      dark: dark,
      wrap: (app) =>
          UncontrolledProviderScope(container: container, child: app),
    );
    await settle(tester);
    return container;
  }

  testWidgets('normal: who, two bars with semantics, reset time, actions', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpProfile(tester);
    expect(find.text('Omar'), findsOneWidget);
    // Shown with break hints after '@' and '.', read as the plain address.
    expect(find.text(breakableEmail('omar@example.com')), findsOneWidget);
    expect(find.bySemanticsLabel('omar@example.com'), findsOneWidget);
    expect(find.text('12 / 30'), findsOneWidget);
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.bySemanticsLabel('Chat, 12 of 30 used'), findsOneWidget);
    expect(find.bySemanticsLabel('Images, 1 of 5 used'), findsOneWidget);
    expect(find.textContaining('Resets at'), findsOneWidget);
    expect(find.textContaining('in about 3 hours'), findsOneWidget);
    expect(find.text(ProfileScreen.nearLimit), findsNothing);
    expect(find.text(ProfileScreen.logOut), findsOneWidget);
    expect(find.text(ProfileScreen.deleteAccount), findsOneWidget);
    // Round 2: section titles are headers; Delete account is an outlined
    // entry in its own section below Log out, never the loudest element.
    for (final title in [
      ProfileScreen.todayHeader,
      ProfileScreen.accountHeader,
      ProfileScreen.dangerHeader,
    ]) {
      expect(
        tester.getSemantics(find.text(title)),
        matchesSemantics(label: title, isHeader: true),
      );
    }
    expect(
      find.widgetWithText(OutlinedButton, ProfileScreen.deleteAccount),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, ProfileScreen.deleteAccount),
      findsNothing,
    );
    expect(
      tester.getTopLeft(find.text(ProfileScreen.dangerHeader)).dy,
      greaterThan(tester.getTopLeft(find.text(ProfileScreen.logOut)).dy),
    );
    // Read on open (AC14): the build plus the open refresh.
    expect(usage.flagCalls, greaterThanOrEqualTo(2));
    handle.dispose();
  });

  testWidgets('near limit and full: status text and icon, not color '
      'alone', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpProfile(
      tester,
      chat: const UsageCount(used: 24, limit: 30),
      image: const UsageCount(used: 5, limit: 5),
    );
    expect(find.text(ProfileScreen.nearLimit), findsOneWidget);
    expect(find.text(ProfileScreen.full), findsOneWidget);
    expect(find.byIcon(Icons.block_outlined), findsOneWidget);
    expect(
      find.bySemanticsLabel('Chat, 24 of 30 used. Almost used up'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Images, 5 of 5 used. Used up for today'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('images disabled: a calm note instead of the bar', (
    tester,
  ) async {
    await pumpProfile(tester, imagesOn: false);
    expect(find.text(ProfileScreen.imagesOff), findsOneWidget);
    expect(find.text('1 / 5'), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });

  testWidgets('loading: a skeleton shaped like the bars', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpProfile(tester, onUsage: () => Completer<FeatureFlags>().future);
    expect(find.bySemanticsLabel(ProfileScreen.loadingUsage), findsOneWidget);
    expect(find.text(ProfileScreen.logOut), findsOneWidget);
    handle.dispose();
  });

  testWidgets('error: Retry reads again; Log out stays available', (
    tester,
  ) async {
    await pumpProfile(tester, onUsage: () async => throw networkError);
    expect(find.text(ProfileScreen.usageError), findsOneWidget);
    expect(find.text(ProfileScreen.logOut), findsOneWidget);

    usage.onFlags = null;
    await tester.tap(find.text(ProfileScreen.retry));
    await settle(tester);
    expect(find.text(ProfileScreen.usageError), findsNothing);
    expect(find.text('12 / 30'), findsOneWidget);
  });

  testWidgets('pull to refresh reads usage again', (tester) async {
    await pumpProfile(tester);
    final before = usage.flagCalls;
    usage.chat = const UsageCount(used: 13, limit: 30);
    await tester.fling(find.text('Omar'), const Offset(0, 400), 1000);
    await settle(tester);
    expect(usage.flagCalls, greaterThan(before));
    expect(find.text('13 / 30'), findsOneWidget);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        final variant = '$size, text x$scale, ${dark ? 'dark' : 'light'}';
        testWidgets('fits: normal, near limit, images off at $variant', (
          tester,
        ) async {
          useWindow(tester, size);
          await pumpProfile(tester, textScale: scale, dark: dark);
          expect(tester.takeException(), isNull);
          await pumpProfile(
            tester,
            chat: const UsageCount(used: 29, limit: 30),
            imagesOn: false,
            textScale: scale,
            dark: dark,
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('fits: error and the delete dialog at $variant', (
          tester,
        ) async {
          useWindow(tester, size);
          await pumpProfile(
            tester,
            onUsage: () async => throw networkError,
            textScale: scale,
            dark: dark,
          );
          expect(tester.takeException(), isNull);
          await reveal(tester, find.text(ProfileScreen.deleteAccount));
          await tester.tap(find.text(ProfileScreen.deleteAccount));
          await settle(tester);
          expect(find.text(DeleteAccountDialog.title), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  group('delete account dialog', () {
    Future<void> openDialog(WidgetTester tester) async {
      await pumpProfile(tester);
      await reveal(tester, find.text(ProfileScreen.deleteAccount));
      await tester.tap(find.text(ProfileScreen.deleteAccount));
      await settle(tester);
    }

    // The dialog's verb (the Profile's own button sits below the dialog).
    Finder confirm() =>
        find.widgetWithText(FilledButton, DeleteAccountDialog.confirm).last;

    Future<void> submit(WidgetTester tester, String password) async {
      await tester.enterText(find.byType(TextFormField), password);
      await tester.tap(confirm());
      await settle(tester);
    }

    testWidgets('explains, asks for the password (obscured), validates', (
      tester,
    ) async {
      await openDialog(tester);
      expect(find.text(DeleteAccountDialog.message), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(confirm());
      await settle(tester);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(auth.deleteAccountCalls, isEmpty);
    });

    testWidgets('wrong password: inline on the field, the dialog stays', (
      tester,
    ) async {
      await openDialog(tester);
      auth.onDeleteAccount = (_) async => throw const ServerException(
        message: 'The password is incorrect.',
        statusCode: 403,
        code: ApiErrorCodes.passwordIncorrect,
      );
      await submit(tester, 'wrong-pass-1');
      expect(find.text('The password is incorrect.'), findsOneWidget);
      expect(find.text(DeleteAccountDialog.title), findsOneWidget);
      // Editing clears it.
      await tester.enterText(find.byType(TextFormField), 'other');
      await tester.pump();
      expect(find.text('The password is incorrect.'), findsNothing);
    });

    testWidgets('too many attempts: the wait, and the verb disabled until '
        'then', (tester) async {
      await openDialog(tester);
      auth.onDeleteAccount = (_) async => throw const ServerException(
        message: ApiErrorCodes.rateLimitedMessage,
        statusCode: 429,
        code: ApiErrorCodes.rateLimited,
        retryAfterSeconds: 600,
      );
      await submit(tester, 'pw-123456');
      expect(
        find.text('Too many attempts. Try again in 10 minutes.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(confirm()).onPressed, isNull);
      await tester.pump(const Duration(seconds: 601));
      expect(tester.widget<FilledButton>(confirm()).onPressed, isNotNull);
    });

    testWidgets('offline: a note, the session is kept, the verb retries', (
      tester,
    ) async {
      await openDialog(tester);
      auth.onDeleteAccount = (_) async => throw networkError;
      await submit(tester, 'pw-123456');
      expect(find.text(networkError.message), findsOneWidget);
      auth.onDeleteAccount = null;
      await tester.tap(confirm());
      await settle(tester);
      expect(auth.deleteAccountCalls, ['pw-123456', 'pw-123456']);
    });
  });

  group('whole app', () {
    Future<AppHarness> openProfile(WidgetTester tester) async {
      final app = AppHarness(
        storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
      );
      await app.pump(tester);
      await tester.tap(find.byTooltip(HomeScreen.profileTooltip));
      await AppHarness.settle(tester);
      return app;
    }

    testWidgets('Log out works even when usage cannot load', (tester) async {
      final app = AppHarness(
        storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
      );
      app.imageRemote.onFlags = () async => throw networkError;
      await app.pump(tester);
      await tester.tap(find.byTooltip(HomeScreen.profileTooltip));
      await AppHarness.settle(tester);
      expect(find.text(ProfileScreen.usageError), findsOneWidget);
      await tester.tap(find.text(ProfileScreen.logOut));
      await AppHarness.settle(tester);
      expect(app.remote.logoutCalls, ['R1']);
      expect(find.text(LoginScreen.headline), findsOneWidget);
    });

    testWidgets('deleted: every store cleared, Login with a one-time '
        'notice', (tester) async {
      final app = await openProfile(tester);
      app.voice.preference.value = false;
      await reveal(tester, find.text(ProfileScreen.deleteAccount));
      await tester.tap(find.text(ProfileScreen.deleteAccount));
      await AppHarness.settle(tester);
      await tester.enterText(find.byType(TextFormField), 'pw-123456');
      await tester.tap(
        find.widgetWithText(FilledButton, DeleteAccountDialog.confirm).last,
      );
      await AppHarness.settle(tester);

      expect(app.remote.deleteAccountCalls, ['pw-123456']);
      expect(app.storage.accessToken, isNull);
      expect(app.storage.refreshToken, isNull);
      expect(app.images.cacheClears, 1);
      expect(app.voice.preference.clears, 1);
      expect(app.container.read(authStateProvider), isA<Unauthenticated>());
      expect(app.container.read(usageProvider).value, Usage.none);
      expect(find.text(LoginScreen.headline), findsOneWidget);
      expect(find.text(LoginScreen.accountDeleted), findsOneWidget);
      // Shown once.
      expect(
        app.container.read(authStateProvider),
        isA<Unauthenticated>().having(
          (s) => s.accountDeleted,
          'accountDeleted',
          isFalse,
        ),
      );
    });
  });
}

/// Scrolls the Profile list until [finder] is built and on screen.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    120,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

/// Bounded settle (the skeleton shimmers forever).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
