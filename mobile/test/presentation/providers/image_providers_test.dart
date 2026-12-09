import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/providers/gallery_view_model.dart';

import '../../helpers/fakes.dart';
import '../../helpers/image_fakes.dart';

void main() {
  late FakeImageRemoteDataSource remote;
  late FakeImages images;
  late ProviderContainer container;

  ProviderContainer make({FakeAuthRemoteDataSource? auth}) {
    images = FakeImages();
    container = ProviderContainer(
      overrides: [
        imageRemoteDataSourceProvider.overrideWithValue(remote),
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        authRemoteDataSourceProvider.overrideWithValue(
          auth ?? FakeAuthRemoteDataSource(),
        ),
        ...images.overrides,
      ],
    );
    addTearDown(container.dispose);
    container.listen(featureFlagsProvider, (_, _) {});
    container.listen(imageGenerationEnabledProvider, (_, _) {});
    return container;
  }

  void signIn() =>
      container.read(authStateProvider.notifier).setAuthenticated(testUser);

  bool enabled() => container.read(imageGenerationEnabledProvider);

  group('feature flags (spec 007 AC21)', () {
    test('signed out: off, and /me/usage is not called', () async {
      remote = FakeImageRemoteDataSource();
      make();
      expect(
        await container.read(featureFlagsProvider.future),
        FeatureFlags.off,
      );
      expect(remote.flagCalls, 0);
      expect(enabled(), isFalse);
    });

    test('read once after login; off while loading (fail closed)', () async {
      remote = FakeImageRemoteDataSource();
      final gate = Completer<FeatureFlags>();
      remote.onFlags = () => gate.future;
      make();
      signIn();
      await Future<void>.delayed(Duration.zero);
      expect(remote.flagCalls, 1);
      expect(enabled(), isFalse, reason: 'loading');
      gate.complete(const FeatureFlags(imageGenerationEnabled: true));
      await container.read(featureFlagsProvider.future);
      expect(enabled(), isTrue);
      expect(remote.flagCalls, 1);
    });

    test('flag off on the server: image actions stay hidden', () async {
      remote = FakeImageRemoteDataSource(flags: FeatureFlags.off);
      make();
      signIn();
      await container.read(featureFlagsProvider.future);
      expect(enabled(), isFalse);
    });

    test('a failed read is off; ensureLoaded (Gallery open) reads again; '
        'a loaded value is not re-read', () async {
      remote = FakeImageRemoteDataSource();
      remote.onFlags = () => Future.error(networkError);
      make();
      signIn();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(featureFlagsProvider).hasError, isTrue);
      expect(enabled(), isFalse);

      remote.onFlags = null;
      final notifier = container.read(featureFlagsProvider.notifier);
      await notifier.ensureLoaded();
      expect(enabled(), isTrue);
      await notifier.ensureLoaded();
      expect(remote.flagCalls, 2);
    });

    test(
      'refresh picks up a server-side change without an app update',
      () async {
        remote = FakeImageRemoteDataSource();
        make();
        signIn();
        await container.read(featureFlagsProvider.future);
        expect(enabled(), isTrue);
        remote.flags = FeatureFlags.off;
        await container.read(featureFlagsProvider.notifier).refresh();
        expect(enabled(), isFalse);
      },
    );

    test('logout resets the flags and empties the image cache', () async {
      remote = FakeImageRemoteDataSource();
      make();
      signIn();
      await container.read(featureFlagsProvider.future);
      await container.read(authStateProvider.notifier).logout();
      expect(enabled(), isFalse);
      expect(images.cacheClears, 1);
    });

    test(
      'a session that ends on its own also empties the image cache',
      () async {
        remote = FakeImageRemoteDataSource();
        make();
        signIn();
        container.read(sessionEventsProvider).emitSessionEnded();
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(images.cacheClears, 1);
      },
    );
  });

  group('gallery view model (spec 007 AC25)', () {
    List<GalleryImage> many(int n) => [
      for (var i = 0; i < n; i++) galleryImage(i),
    ];

    GalleryState gallery() =>
        container.read(galleryViewModelProvider).requireValue;

    Future<void> load() async {
      make();
      container.listen(galleryViewModelProvider, (_, _) {});
      await container.read(galleryViewModelProvider.future);
    }

    test(
      'first page newest first; pages with before = the oldest held id',
      () async {
        remote = FakeImageRemoteDataSource(images: many(45));
        await load();
        expect(gallery().items, hasLength(GalleryViewModel.pageSize));
        expect(gallery().hasMore, isTrue);
        await container.read(galleryViewModelProvider.notifier).loadMore();
        expect(remote.pageCalls, [null, imageId(29)]);
        expect(gallery().items, hasLength(45));
        expect(gallery().hasMore, isFalse);
        await container.read(galleryViewModelProvider.notifier).loadMore();
        expect(remote.pageCalls, hasLength(2), reason: 'no more pages');
      },
    );

    test(
      'a failed page keeps the images and pauses until retryLoadMore',
      () async {
        remote = FakeImageRemoteDataSource(images: many(40));
        await load();
        remote.onPage = (_) => Future.error(networkError);
        final vm = container.read(galleryViewModelProvider.notifier);
        await vm.loadMore();
        expect(gallery().loadMore, LoadMoreStatus.error);
        expect(gallery().items, hasLength(30));
        await vm.loadMore();
        expect(remote.pageCalls, hasLength(2), reason: 'paused');
        remote.onPage = null;
        await vm.retryLoadMore();
        expect(gallery().items, hasLength(40));
        expect(gallery().loadMore, LoadMoreStatus.idle);
      },
    );

    test('duplicates across pages are dropped', () async {
      remote = FakeImageRemoteDataSource(images: many(31));
      await load();
      remote.onPage = (_) async => GalleryPage(
        items: [galleryImage(29), galleryImage(30)],
        hasMore: false,
      );
      await container.read(galleryViewModelProvider.notifier).loadMore();
      expect(gallery().items.map((i) => i.id).toSet(), hasLength(31));
      expect(gallery().items, hasLength(31));
    });

    test('first-page error; retry loads', () async {
      remote = FakeImageRemoteDataSource(images: many(2));
      remote.onPage = (_) => Future.error(networkError);
      make();
      container.listen(galleryViewModelProvider, (_, _) {});
      await expectLater(
        container.read(galleryViewModelProvider.future),
        throwsA(anything),
      );
      remote.onPage = null;
      await container.read(galleryViewModelProvider.notifier).retry();
      expect(gallery().items, hasLength(2));
    });

    test('refresh failure keeps the images and throws for the toast', () async {
      remote = FakeImageRemoteDataSource(images: many(3));
      await load();
      remote.onPage = (_) => Future.error(networkError);
      await expectLater(
        container.read(galleryViewModelProvider.notifier).refresh(),
        throwsA(anything),
      );
      expect(gallery().items, hasLength(3));
    });
  });
}
