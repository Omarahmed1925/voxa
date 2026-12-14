import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/presentation/images/image_viewer.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/presentation/report/report_sheet.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/providers/gallery_view_model.dart';
import 'package:voxa/widgets/api_image.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/paginated_list_footer.dart';
import 'package:voxa/widgets/state_view.dart';

/// The Gallery (spec 007 AC25-26): the user's generated images, newest
/// first, in a grid (2 columns on phones, more on wider windows). Tap opens
/// the viewer, which can go to the image's conversation. With image
/// generation off, an empty Gallery says it is coming soon; existing images
/// stay viewable.
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  static const String title = 'Gallery';
  static const String loadingLabel = 'Loading images';
  static const String loadingMoreLabel = 'Loading more images';
  static const String emptyTitle = 'No images yet';
  static const String emptyMessage =
      'Ask the assistant to draw something and it appears here.';
  static const String startChat = 'Start a chat';
  static const String disabledTitle = 'Image generation is coming soon';
  static const String disabledMessage =
      'Images you create in a chat will appear here.';
  static const String errorTitle = "Couldn't load your images";
  static const String errorMessage = 'Check your connection and try again.';
  static const String refreshFailed = "Couldn't refresh the Gallery";
  static const String endLabel = 'No more images';
  static const String startChatFailed = "Couldn't create a chat.";
  static const String hiddenTile = 'Reported';
  static const String hiddenTileLabel = 'Reported image, hidden';
  static const String showHiddenHint = 'Show the image';
  static const String hiddenTileTap = 'Tap to view';

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  final ScrollController _scroll = ScrollController();
  bool _creating = false;

  GalleryViewModel get _vm => ref.read(galleryViewModelProvider.notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_prefetch);
    // AC21: a failed flag read is retried when the Gallery opens.
    unawaited(ref.read(featureFlagsProvider.notifier).ensureLoaded());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Loads the next page a screen before the end.
  void _prefetch() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.extentAfter < position.viewportDimension) {
      unawaited(_vm.loadMore());
    }
  }

  Future<void> _refresh() async {
    try {
      await _vm.refresh();
    } on AppException {
      if (mounted) AppToast.error(context, GalleryScreen.refreshFailed);
    }
  }

  /// "Start a chat": a new conversation, opened in place of the Gallery (Back
  /// returns to Home, which refreshes its list).
  Future<void> _startChat() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final created = await ref
          .read(createConversationUseCaseProvider)
          .invoke();
      if (!mounted) return;
      context.pushReplacement(AppRoutes.chatPath(created.id));
    } on AppException catch (e) {
      if (!mounted) return;
      AppToast.error(
        context,
        '${GalleryScreen.startChatFailed} ${e.message}',
        action: ToastAction(StateView.retryLabel, _startChat),
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _openImage(GalleryImage image) {
    unawaited(
      ImageViewer.open(
        context,
        path: image.url,
        prompt: image.prompt,
        heroTag: imageHeroTag('gallery', image.url),
        onOpenConversation: () =>
            unawaited(context.push(AppRoutes.chatPath(image.conversationId))),
        onReport: image.reported
            ? null
            : (viewerContext) => _reportFrom(viewerContext, image),
      ),
    );
  }

  /// The report flow (spec 010) from a tile or the viewer; the tile is hidden
  /// once the server has the report.
  Future<bool> _reportFrom(BuildContext from, GalleryImage image) async {
    final reported = await reportContent(from, ReportedImage(image.id));
    if (reported && mounted) _vm.markReported(image.id);
    return reported;
  }

  @override
  Widget build(BuildContext context) {
    final gallery = ref.watch(galleryViewModelProvider);
    final flags = ref.watch(featureFlagsProvider);
    final enabled = ref.watch(imageGenerationEnabledProvider);
    final list = gallery.value;
    // A new page can leave the screen still not full: keep loading.
    if (list != null && list.hasMore && list.loadMore == LoadMoreStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _prefetch();
      });
    }
    // An empty Gallery waits for the flag, so it never flashes "coming soon"
    // before "No images yet".
    final value = list != null && list.items.isEmpty && flags.isLoading
        ? const AsyncLoading<GalleryState>()
        : gallery;
    return Scaffold(
      appBar: AppBar(title: const Text(GalleryScreen.title)),
      body: SafeArea(
        child: AsyncStateSwitcher<GalleryState>(
          value: value,
          isEmpty: (s) => s.items.isEmpty,
          loading: (_) => const _GridSkeleton(),
          empty: (_) => enabled
              ? StateView.empty(
                  icon: Icons.photo_library_outlined,
                  title: GalleryScreen.emptyTitle,
                  message: GalleryScreen.emptyMessage,
                  actionLabel: GalleryScreen.startChat,
                  actionIcon: Icons.add,
                  actionVariant: AppButtonVariant.primary,
                  actionLoading: _creating,
                  onAction: () => unawaited(_startChat()),
                )
              // Not an error: no spinner, no error color, no action.
              : const StateView.empty(
                  icon: Icons.image_outlined,
                  title: GalleryScreen.disabledTitle,
                  message: GalleryScreen.disabledMessage,
                ),
          error: (_, _) => StateView.error(
            title: GalleryScreen.errorTitle,
            message: GalleryScreen.errorMessage,
            onAction: () => unawaited(_vm.retry()),
          ),
          data: (_, data) => RefreshIndicator(
            onRefresh: _refresh,
            child: _Grid(
              state: data,
              controller: _scroll,
              onOpen: _openImage,
              onReport: (image) => unawaited(_reportFrom(context, image)),
              onRetryLoadMore: () => unawaited(_vm.retryLoadMore()),
            ),
          ),
        ),
      ),
    );
  }
}

const SliverGridDelegate _gridDelegate =
    SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: AppSizes.galleryTileMaxExtent,
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
    );

const EdgeInsets _gridPadding = EdgeInsets.all(AppSpacing.lg);

class _Grid extends StatelessWidget {
  const _Grid({
    required this.state,
    required this.controller,
    required this.onOpen,
    required this.onReport,
    required this.onRetryLoadMore,
  });

  final GalleryState state;
  final ScrollController controller;
  final ValueChanged<GalleryImage> onOpen;
  final ValueChanged<GalleryImage> onReport;
  final VoidCallback onRetryLoadMore;

  @override
  Widget build(BuildContext context) {
    final footer = switch (state.loadMore) {
      LoadMoreStatus.loading => FooterStatus.loading,
      LoadMoreStatus.error => FooterStatus.error,
      LoadMoreStatus.idle =>
        state.hasMore ? FooterStatus.idle : FooterStatus.end,
    };
    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: _gridPadding,
          sliver: SliverGrid.builder(
            gridDelegate: _gridDelegate,
            itemCount: state.items.length,
            itemBuilder: (context, index) {
              final image = state.items[index];
              return _Tile(
                key: ValueKey(image.id),
                image: image,
                onTap: () => onOpen(image),
                onReport: image.reported ? null : () => onReport(image),
              );
            },
          ),
        ),
        if (footer == FooterStatus.loading)
          // Tiles where the next tiles will appear, not list rows.
          SliverPadding(
            padding: _gridPadding.copyWith(top: 0),
            sliver: const _SkeletonTiles(
              count: AppSizes.footerSkeletonRows,
              label: GalleryScreen.loadingMoreLabel,
            ),
          )
        else
          SliverToBoxAdapter(
            child: PaginatedListFooter(
              status: footer,
              onRetry: onRetryLoadMore,
              endLabel: state.items.length > GalleryViewModel.pageSize
                  ? GalleryScreen.endLabel
                  : null,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
      ],
    );
  }
}

/// One image: square, rounded, decoded at the tile's pixel width. Screen
/// readers hear the prompt (one button per tile).
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.image,
    required this.onTap,
    this.onReport,
  });

  final GalleryImage image;
  final VoidCallback onTap;

  /// Touch and hold, or the screen reader's "Report image" action.
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final tag = imageHeroTag('gallery', image.url);
    final shape = BorderRadius.circular(AppRadius.md);
    final onReport = this.onReport;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: image.reported
          ? GalleryScreen.hiddenTileLabel
          : generatedImageLabel(image.prompt),
      onTapHint: image.reported ? GalleryScreen.showHiddenHint : null,
      customSemanticsActions: onReport == null
          ? null
          : {
              const CustomSemanticsAction(label: ReportButton.reportImage):
                  onReport,
            },
      excludeSemantics: true,
      // A hairline edge so light images keep their tile shape.
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: AppSizes.hairline,
          ),
          borderRadius: shape,
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: LayoutBuilder(
            builder: (context, constraints) => Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                onLongPress: onReport,
                child: image.reported
                    ? _HiddenTile(scheme: scheme)
                    : HeroMode(
                        enabled: !AppMotion.reduced(context),
                        child: Hero(
                          tag: tag,
                          // Generated art is content, not chrome: transparent parts
                          // sit on the light paper in both themes, as in the chat
                          // bubble, instead of a dark fill (007 UI review).
                          child: ColoredBox(
                            color: AppPalette.light.surface,
                            child: ApiImage(
                              path: image.url,
                              cacheWidth:
                                  (constraints.maxWidth *
                                          MediaQuery.devicePixelRatioOf(
                                            context,
                                          ))
                                      .round(),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) => const CustomScrollView(
    physics: NeverScrollableScrollPhysics(),
    slivers: [
      SliverPadding(
        padding: _gridPadding,
        sliver: _SkeletonTiles(
          count: AppSizes.gallerySkeletonTiles,
          label: GalleryScreen.loadingLabel,
        ),
      ),
    ],
  );
}

class _SkeletonTiles extends StatelessWidget {
  const _SkeletonTiles({required this.count, required this.label});

  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tone = Theme.of(context).colorScheme.surfaceContainerHighest;
    return SliverSemantics(
      label: label,
      container: true,
      sliver: SliverGrid.builder(
        gridDelegate: _gridDelegate,
        itemCount: count,
        itemBuilder: (context, _) => ExcludeSemantics(
          child: Skeletonizer(
            ignoreContainers: true,
            child: Skeleton.leaf(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tone,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A reported image's tile (spec 010): the picture stays hidden behind a
/// quiet mark; tapping it opens the viewer for a user who wants to see it.
class _HiddenTile extends StatelessWidget {
  const _HiddenTile({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          // Scales down rather than clipping in a small tile at 200% text.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.visibility_off_outlined,
                  size: AppSizes.iconMd,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  GalleryScreen.hiddenTile,
                  textAlign: TextAlign.center,
                  style: text.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                // Round-2 UX review: say that a tap still shows the image.
                Text(
                  GalleryScreen.hiddenTileTap,
                  textAlign: TextAlign.center,
                  style: text.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
