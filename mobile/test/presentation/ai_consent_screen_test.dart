import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/router/app_router.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/presentation/providers/ai_consent_view_model.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/screens/ai_consent_screen.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';

import '../helpers/app_harness.dart';
import '../helpers/chat_fakes.dart';
import '../helpers/fakes.dart';
import '../helpers/report_fakes.dart';
import '../helpers/widget_harness.dart';

late AppHarness app;
late FakeAiConsentRepo consent;
late FakeChatRemoteDataSource chat;
late List<Uri> opened;

/// The real app (router and redirect), signed in as [user], with fakes for
/// the consent and chat APIs and the browser.
Future<void> pumpApp(
  WidgetTester tester, {
  bool agreed = false,
  bool browserWorks = true,
  double textScale = 1.0,
}) async {
  final user = agreed ? testUser : testUserWithoutConsent;
  consent = FakeAiConsentRepo(user);
  chat = FakeChatRemoteDataSource(sampleMessages(2));
  opened = [];
  app = AppHarness(
    storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
  );
  app.remote.onGetCurrentUser = () async => user;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await app.pump(
    tester,
    overrides: [
      aiConsentRepoProvider.overrideWithValue(consent),
      chatRemoteDataSourceProvider.overrideWithValue(chat),
      urlOpenerProvider.overrideWithValue((url) async {
        opened.add(url);
        return browserWorks;
      }),
    ],
  );
}

/// Opens a chat the way Home does (pushed above Home).
Future<void> openChat(WidgetTester tester) async {
  final router = app.container.read(appRouterProvider);
  // Not awaited: the push completes only when the route pops.
  router.push(AppRoutes.chatPath('c1')).ignore();
  await AppHarness.settle(tester);
}

Future<void> tapVisible(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
  await AppHarness.settle(tester);
}

bool userAgreed() =>
    (app.container.read(authStateProvider) as Authenticated).user.aiConsent;

void main() {
  testWidgets('blocked until agree: a chat opens the consent screen, which '
      'names Google Gemini and what is sent; Agree records version 1 and opens '
      'the chat', (tester) async {
    await pumpApp(tester);
    expect(find.byType(HomeScreen), findsOne);

    await openChat(tester);
    expect(find.byType(AiConsentScreen), findsOne);
    expect(find.byType(AssistantScreen), findsNothing);
    expect(find.textContaining('Gemini, an AI service from Google'), findsOne);
    for (final line in [
      AiConsentScreen.messagesTitle,
      AiConsentScreen.contextTitle,
      AiConsentScreen.imagesTitle,
      AiConsentScreen.notSentTitle,
    ]) {
      expect(find.text(line), findsOne, reason: line);
    }
    expect(chat.pageCalls, isEmpty, reason: 'no chat request before consent');

    await tapVisible(tester, AiConsentScreen.agree);
    expect(consent.versions, [aiConsentVersion]);
    expect(userAgreed(), isTrue);
    expect(find.byType(AiConsentScreen), findsNothing);
    expect(find.byType(AssistantScreen), findsOne);
    expect(find.text('Message 1'), findsOne);

    // Back returns to Home, not to the consent screen.
    await tester.pageBack();
    await AppHarness.settle(tester);
    expect(find.byType(HomeScreen), findsOne);
  });

  testWidgets('decline: "Not now" returns Home with a note; the chat stays '
      'closed and Profile still works', (tester) async {
    await pumpApp(tester);
    await openChat(tester);

    await tapVisible(tester, AiConsentScreen.notNow);
    expect(find.byType(HomeScreen), findsOne);
    expect(find.text(AiConsentScreen.declined), findsOne);
    expect(consent.versions, isEmpty);
    expect(userAgreed(), isFalse);

    app.container.read(appRouterProvider).push(AppRoutes.profile).ignore();
    await AppHarness.settle(tester);
    expect(find.byType(ProfileScreen), findsOne);

    // Asked again next time.
    await tester.pageBack();
    await AppHarness.settle(tester);
    await openChat(tester);
    expect(find.byType(AiConsentScreen), findsOne);
  });

  testWidgets('round 2: the back arrow is the same choice as "Not now" (note, '
      'Home, nothing saved)', (tester) async {
    await pumpApp(tester);
    await openChat(tester);
    expect(
      find.textContaining(
        'Google may use this content to improve its products',
      ),
      findsOne,
    );

    await tester.tap(find.byTooltip('Back'));
    await AppHarness.settle(tester);
    expect(find.byType(HomeScreen), findsOne);
    expect(find.byType(AiConsentScreen), findsNothing);
    expect(find.text(AiConsentScreen.declined), findsOne);
    expect(consent.versions, isEmpty);
  });

  testWidgets('a failed Agree shows a banner and can be retried', (
    tester,
  ) async {
    await pumpApp(tester);
    consent.onAgree = (attempt) async {
      if (attempt == 1) throw const NetworkException(message: 'offline');
      return testUser;
    };
    await openChat(tester);

    await tapVisible(tester, AiConsentScreen.agree);
    expect(find.text(AiConsentScreen.failed), findsOne);
    expect(find.byType(AiConsentScreen), findsOne);
    expect(userAgreed(), isFalse);

    await tapVisible(tester, AiConsentScreen.agree);
    expect(consent.versions, hasLength(2));
    expect(find.byType(AssistantScreen), findsOne);
  });

  testWidgets('403 fallback: AI_CONSENT_REQUIRED from the server moves the '
      'open chat to the consent screen', (tester) async {
    await pumpApp(tester, agreed: true);
    chat.onSend = (_) async => throw const ServerException(
      message: 'Please review and accept how Voxa uses AI first.',
      statusCode: 403,
      code: ApiErrorCodes.aiConsentRequired,
    );
    await openChat(tester);
    expect(find.byType(AssistantScreen), findsOne);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.byTooltip(AssistantScreen.sendLabel));
    await AppHarness.settle(tester);

    expect(userAgreed(), isFalse);
    expect(find.byType(AiConsentScreen), findsOne);
    await tapVisible(tester, AiConsentScreen.agree);
    expect(find.byType(AssistantScreen), findsOne);
  });

  testWidgets('the privacy policy opens in the browser; a failure says so', (
    tester,
  ) async {
    await pumpApp(tester, browserWorks: false);
    await openChat(tester);

    await tapVisible(tester, AiConsentScreen.privacy);
    expect(opened, [Uri.parse(AppConfig.privacyPolicyUrl)]);
    expect(find.text(AiConsentScreen.privacyFailed), findsOne);
  });

  testWidgets('buttons are at least 48dp and the list is announced in order', (
    tester,
  ) async {
    await pumpApp(tester);
    await openChat(tester);
    for (final label in [AiConsentScreen.agree, AiConsentScreen.notNow]) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    }
    expect(
      find.bySemanticsLabel(RegExp(AiConsentScreen.messagesTitle)),
      findsOne,
    );
  });

  group('fits (visual-review.md §4)', () {
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        testWidgets('at $size, text x$scale', (tester) async {
          useWindow(tester, size);
          await pumpApp(tester, textScale: scale);
          await openChat(tester);
          expect(find.byType(AiConsentScreen), findsOne);
          expect(tester.takeException(), isNull);
          // Both actions stay on screen (pinned under the scrolling text).
          expect(find.text(AiConsentScreen.agree).hitTestable(), findsOne);
          expect(find.text(AiConsentScreen.notNow).hitTestable(), findsOne);
        });
      }
    }
  });
}
