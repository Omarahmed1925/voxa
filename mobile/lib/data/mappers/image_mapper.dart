import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/dto/image_page_dto.dart';
import 'package:voxa/data/dto/usage_dto.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/domain/models/usage.dart';

extension UsageMapper on UsageDto {
  /// A missing flag is off (fail closed); missing or malformed counts are
  /// `null` (the Profile then shows no bar for them).
  Usage toUsage() => Usage(
    imageGenerationEnabled: imageGenerationEnabled ?? false,
    resetsAt: resetsAt == null ? null : DateTime.tryParse(resetsAt!)?.toUtc(),
    chat: chat == null
        ? null
        : UsageCount(used: chat!.used, limit: chat!.limit),
    image: image == null
        ? null
        : UsageCount(used: image!.used, limit: image!.limit),
  );
}

extension ImageItemMapper on ImageItemDto {
  /// Throws [ServerException.invalidResponse] when a field is missing, the
  /// date does not parse, or the URL is not an image path of this API.
  GalleryImage toGalleryImage() {
    final id = this.id;
    final url = this.url;
    final conversationId = this.conversationId;
    final prompt = this.prompt;
    final created = createdAt == null ? null : DateTime.tryParse(createdAt!);
    if (id == null ||
        id.isEmpty ||
        !ApiEndpoints.isImagePath(url) ||
        conversationId == null ||
        conversationId.isEmpty ||
        prompt == null ||
        created == null) {
      throw const ServerException.invalidResponse();
    }
    return GalleryImage(
      id: id,
      url: url!,
      conversationId: conversationId,
      prompt: prompt,
      createdAt: created,
      reported: reported ?? false,
    );
  }
}

extension ImagePageMapper on ImagePageDto {
  GalleryPage toGalleryPage() {
    final items = this.items;
    final hasMore = this.hasMore;
    if (items == null || hasMore == null) {
      throw const ServerException.invalidResponse();
    }
    return GalleryPage(
      items: [for (final item in items) item.toGalleryImage()],
      hasMore: hasMore,
    );
  }
}
