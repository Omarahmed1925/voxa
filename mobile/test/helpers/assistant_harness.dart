import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/talk/talk_screen.dart';

import 'chat_fakes.dart';
import 'fakes.dart';
import 'image_fakes.dart';
import 'voice_fakes.dart';
import 'widget_harness.dart';

/// The Assistant screen behind a router (so it can pop), with a fake chat
/// API ([remote]) and fake voice edges ([voice]).
late FakeChatRemoteDataSource remote;
late VoiceFakes voice;

/// The router of the last [pumpAssistant] (Talk is `/chat/c1/talk`).
late GoRouter assistantRouter;

/// Today's counts as given; a refresh changes nothing.
class FixedUsage extends UsageViewModel {
  FixedUsage(this.usage);

  final Usage usage;

  @override
  Future<Usage> build() async => usage;

  @override
  Future<void> refresh() async {}
}

/// The test images of the last [pumpAssistant].
late FakeImages images;

Future<void> pumpAssistant(
  WidgetTester tester, {
  int messages = 0,
  double textScale = 1.0,
  bool dark = false,
  bool reduceMotion = false,
  bool settle = true,
  void Function(FakeChatRemoteDataSource remote)? setUp,
  void Function(VoiceFakes voice)? setUpVoice,
  bool? imagesEnabled = false,
  FakeImages? testImages,
  Usage? usage,
  List<Override> overrides = const [],
}) async {
  images = testImages ?? FakeImages();
  remote = FakeChatRemoteDataSource(sampleMessages(messages));
  setUp?.call(remote);
  voice = VoiceFakes();
  setUpVoice?.call(voice);
  final container = ProviderContainer(
    overrides: [
      ...overrides,
      chatRemoteDataSourceProvider.overrideWithValue(remote),
      tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
      ...voice.overrides,
      ...images.overrides,
      if (usage != null) usageProvider.overrideWith(() => FixedUsage(usage)),
      fixedFlags(imagesEnabled),
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) =>
            AssistantScreen(conversationId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: AppRoutes.talk,
            builder: (_, state) =>
                TalkScreen(conversationId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  assistantRouter = router;
  await pumpThemed(
    tester,
    const SizedBox(),
    router: router,
    textScale: textScale,
    dark: dark,
    reduceMotion: reduceMotion,
    wrap: (app) => UncontrolledProviderScope(container: container, child: app),
  );
  unawaited(router.push('/chat/c1'));
  if (settle) await settleAssistant(tester);
}

/// Bounded settle (the thinking dots and the mic ring animate forever).
Future<void> settleAssistant(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(AppMotion.tokens.short);
  }
}
