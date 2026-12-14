import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;

export 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;

/// The Gallery: the images loaded so far (newest first) and paging.
class GalleryState {
  const GalleryState({
    required this.items,
    required this.hasMore,
    this.loadMore = LoadMoreStatus.idle,
  });

  final List<GalleryImage> items;
  final bool hasMore;
  final LoadMoreStatus loadMore;

  GalleryState copyWith({
    List<GalleryImage>? items,
    bool? hasMore,
    LoadMoreStatus? loadMore,
  }) => GalleryState(
    items: items ?? this.items,
    hasMore: hasMore ?? this.hasMore,
    loadMore: loadMore ?? this.loadMore,
  );
}

/// Keyset paging over `GET /images` (ui-system.md §4A): one request at a
/// time, rows de-duplicated by id, a failed page keeps the rows and pauses
/// until [retryLoadMore]. Prompts are never logged.
class GalleryViewModel extends AsyncNotifier<GalleryState> {
  static const int pageSize = 30;

  @override
  Future<GalleryState> build() async {
    final page = await _page(null);
    return GalleryState(items: page.items, hasMore: page.hasMore);
  }

  Future<GalleryPage> _page(String? before) => ref
      .read(listImagesUseCaseProvider)
      .invoke(before: before, size: pageSize);

  /// The full-screen error's Retry.
  Future<void> retry() async {
    state = const AsyncLoading();
    final next = await AsyncValue.guard(build);
    if (ref.mounted) state = next;
  }

  /// Pull-to-refresh: the first page again; the rows stay until it arrives.
  Future<void> refresh() async {
    try {
      final page = await _page(null);
      if (ref.mounted) {
        state = AsyncData(
          GalleryState(items: page.items, hasMore: page.hasMore),
        );
      }
    } on AppException {
      // The rows on screen stay; the screen toasts.
      rethrow;
    }
  }

  Future<void> loadMore({bool force = false}) async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.items.isEmpty ||
        current.loadMore == LoadMoreStatus.loading ||
        (current.loadMore == LoadMoreStatus.error && !force)) {
      return;
    }
    _update((s) => s.copyWith(loadMore: LoadMoreStatus.loading));
    try {
      final page = await _page(current.items.last.id);
      if (!ref.mounted) return;
      _update((s) {
        final known = {for (final image in s.items) image.id};
        return s.copyWith(
          items: [
            ...s.items,
            for (final image in page.items)
              if (!known.contains(image.id)) image,
          ],
          hasMore: page.hasMore,
          loadMore: LoadMoreStatus.idle,
        );
      });
    } on AppException {
      if (ref.mounted) {
        _update((s) => s.copyWith(loadMore: LoadMoreStatus.error));
      }
    }
  }

  Future<void> retryLoadMore() => loadMore(force: true);

  /// The user reported this image (spec 010): its tile is hidden from now on.
  void markReported(String imageId) {
    _update(
      (s) => s.copyWith(
        items: [
          for (final image in s.items)
            image.id == imageId ? image.copyWith(reported: true) : image,
        ],
      ),
    );
  }

  void _update(GalleryState Function(GalleryState) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}

/// Disposed when the Gallery closes: it reloads on the next visit. No
/// automatic retry: the error state's Retry is the user's choice.
final galleryViewModelProvider =
    AsyncNotifierProvider.autoDispose<GalleryViewModel, GalleryState>(
      GalleryViewModel.new,
      retry: (_, _) => null,
    );
