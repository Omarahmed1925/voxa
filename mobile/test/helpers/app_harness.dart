import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';

import 'fakes.dart';
import 'image_fakes.dart';
import 'voice_fakes.dart';

/// The real app (router, theme, view models, repositories, use cases) with
/// fakes at the edges: health repo, remote auth and conversation data
/// sources, token storage, and a fixed clock ([testNow]).
class AppHarness {
  AppHarness({
    FakeHealthRepo? health,
    InMemoryTokenStorage? storage,
    FakeConversationRemoteDataSource? conversations,
  }) : health = health ?? FakeHealthRepo(autoHealthy: true),
       storage = storage ?? InMemoryTokenStorage(),
       conversations = conversations ?? FakeConversationRemoteDataSource();

  final FakeHealthRepo health;
  final InMemoryTokenStorage storage;
  final FakeConversationRemoteDataSource conversations;
  final FakeAuthRemoteDataSource remote = FakeAuthRemoteDataSource();
  final VoiceFakes voice = VoiceFakes();
  final FakeImages images = FakeImages();
  final FakeImageRemoteDataSource imageRemote = FakeImageRemoteDataSource();
  late final ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    container = ProviderContainer(
      overrides: [
        ...overrides,
        healthRepoProvider.overrideWithValue(health),
        tokenStorageProvider.overrideWithValue(storage),
        authRemoteDataSourceProvider.overrideWithValue(remote),
        conversationRemoteDataSourceProvider.overrideWithValue(conversations),
        clockProvider.overrideWithValue(() => testNow),
        ...voice.overrides,
        ...images.overrides,
        ...imageRemote.overrides,
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const VoxaApp()),
    );
    await settle(tester);
  }

  /// Like pumpAndSettle, but bounded (spinners animate forever). Two seconds
  /// covers the page transition between routes.
  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

Finder fieldError(String fieldLabel, String message) => find.descendant(
  of: find.widgetWithText(TextFormField, fieldLabel),
  matching: find.text(message),
);
