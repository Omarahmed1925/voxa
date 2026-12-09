import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/data_sources/image_remote_data_source.dart';
import 'package:voxa/data/data_sources/usage_remote_data_source.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';

import 'chat_fakes.dart';

/// A 36-character id, so the URL is an image path of this API.
String imageId(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

String imagePath(int n) => '/api/v1/images/${imageId(n)}';

GalleryImage galleryImage(int n, {String? prompt}) => GalleryImage(
  id: imageId(n),
  url: imagePath(n),
  conversationId: 'c1',
  prompt: prompt ?? 'A watercolor fox number $n',
  createdAt: chatT0.subtract(Duration(minutes: n)),
);

Message imageMessage(int n, {String? prompt}) => Message(
  id: 'img$n',
  role: MessageRole.assistant,
  content: prompt ?? 'Draw a watercolor fox number $n',
  createdAt: chatT0.add(Duration(minutes: n)),
  type: MessageType.image,
  imageUrl: imagePath(n),
);

/// In-memory `/me/usage` and `/images` with keyset pages and hooks.
class FakeImageRemoteDataSource
    implements ImageRemoteDataSource, UsageRemoteDataSource {
  FakeImageRemoteDataSource({
    this.flags = const FeatureFlags(imageGenerationEnabled: true),
    List<GalleryImage>? images,
  }) : stored = [...?images];

  FeatureFlags flags;

  /// The counts `/me/usage` answers with (the flag comes from [flags]).
  UsageCount chat = const UsageCount(used: 0, limit: 30);
  UsageCount image = const UsageCount(used: 0, limit: 5);

  /// Newest first, like the server.
  final List<GalleryImage> stored;
  int flagCalls = 0;
  final List<String?> pageCalls = [];
  Future<FeatureFlags> Function()? onFlags;
  Future<GalleryPage> Function(String? before)? onPage;

  @override
  Future<Usage> usage() async {
    flagCalls++;
    final current = await (onFlags?.call() ?? Future.value(flags));
    return Usage(
      imageGenerationEnabled: current.imageGenerationEnabled,
      resetsAt: DateTime.utc(2026, 12, 8),
      chat: chat,
      image: image,
    );
  }

  /// Both data source overrides (`/me/usage` and `/images`).
  List<Override> get overrides => [
    imageRemoteDataSourceProvider.overrideWithValue(this),
    usageRemoteDataSourceProvider.overrideWithValue(this),
  ];

  @override
  Future<GalleryPage> images({String? before, required int size}) {
    pageCalls.add(before);
    final hook = onPage;
    if (hook != null) return hook(before);
    final start = before == null
        ? 0
        : stored.indexWhere((i) => i.id == before) + 1;
    final end = (start + size).clamp(0, stored.length);
    return Future.value(
      GalleryPage(
        items: stored.sublist(start, end),
        hasMore: end < stored.length,
      ),
    );
  }
}

const networkError = NetworkException(
  message: 'Check your connection and try again.',
);

/// Test images: [ready] shows a solid image at once, otherwise every image
/// fails to load (the "Couldn't load image" state). [requests] lists every
/// path asked for.
class FakeImages {
  FakeImages({this.image, this.hang = false});

  /// From `createTestImage` in `setUpAll`; `null` makes every image fail.
  final ui.Image? image;

  /// Every image stays loading (the placeholder state).
  final bool hang;
  final List<String> requests = [];

  /// The decode width asked for, per request (same order as [requests]).
  final List<int?> cacheWidths = [];
  int cacheClears = 0;

  ImageProvider provide(String path, {int? cacheWidth}) {
    requests.add(path);
    cacheWidths.add(cacheWidth);
    return _TestImage(path, image, hang: hang);
  }

  List<Override> get overrides => [
    apiImageProvider.overrideWithValue(provide),
    clearImageCacheProvider.overrideWithValue(() async => cacheClears++),
  ];
}

@immutable
class _TestImage extends ImageProvider<_TestImage> {
  const _TestImage(this.path, this.image, {this.hang = false});

  final String path;
  final ui.Image? image;
  final bool hang;

  @override
  Future<_TestImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_TestImage key, ImageDecoderCallback decode) {
    final image = this.image;
    if (hang) {
      return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
    }
    return OneFrameImageStreamCompleter(
      image == null
          ? Future<ImageInfo>.error(StateError('image failed'))
          : Future.value(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _TestImage &&
      other.path == path &&
      other.image == image &&
      other.hang == hang;

  @override
  int get hashCode => Object.hash(path, image, hang);
}

/// The flags as if `/me/usage` answered [flags] (no auth needed); `null`
/// keeps them loading forever.
class FixedFeatureFlags extends FeatureFlagsViewModel {
  FixedFeatureFlags(this.flags);

  final FeatureFlags? flags;
  int refreshes = 0;
  int ensureCalls = 0;

  @override
  Future<void> ensureLoaded() async {
    ensureCalls++;
  }

  @override
  Future<FeatureFlags> build() {
    final flags = this.flags;
    return flags == null
        ? Completer<FeatureFlags>().future
        : Future.value(flags);
  }

  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

Override fixedFlags(bool? enabled) => featureFlagsProvider.overrideWith(
  () => FixedFeatureFlags(
    enabled == null ? null : FeatureFlags(imageGenerationEnabled: enabled),
  ),
);

/// A stored image turn for [prompt], as `done` carries it.
ChatExchange imageExchange(String prompt, {int n = 1}) {
  final user = Message(
    id: 'iu$n',
    role: MessageRole.user,
    content: prompt,
    createdAt: chatT0.add(Duration(hours: 2, seconds: n * 2)),
  );
  final reply = Message(
    id: 'ia$n',
    role: MessageRole.assistant,
    content: prompt,
    createdAt: chatT0.add(Duration(hours: 2, seconds: n * 2 + 1)),
    type: MessageType.image,
    imageUrl: imagePath(n),
  );
  return ChatExchange(
    userMessage: user,
    assistantMessage: reply,
    conversation: Conversation(
      id: 'c1',
      title: prompt,
      createdAt: chatT0,
      updatedAt: reply.createdAt,
    ),
  );
}

/// A streamed image turn: pending, then done (or [failure]).
Stream<ChatStreamEvent> imageTurn(
  String prompt, {
  AppException? failure,
}) async* {
  yield const ChatStreamImagePending();
  yield failure == null
      ? ChatStreamDone(imageExchange(prompt))
      : ChatStreamFailed(failure);
}
