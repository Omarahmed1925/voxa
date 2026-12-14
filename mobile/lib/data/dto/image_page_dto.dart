/// Wire format of one `ImageItemResponse`. Nullable fields: the mapper decides
/// what is required.
class ImageItemDto {
  final String? id;
  final String? url;
  final String? conversationId;
  final String? prompt;
  final String? createdAt;
  final bool? reported;

  const ImageItemDto({
    this.id,
    this.url,
    this.conversationId,
    this.prompt,
    this.createdAt,
    this.reported,
  });

  factory ImageItemDto.fromJson(Map<String, dynamic> json) => ImageItemDto(
    id: _string(json['id']),
    url: _string(json['url']),
    conversationId: _string(json['conversationId']),
    prompt: _string(json['prompt']),
    createdAt: _string(json['createdAt']),
    reported: json['reported'] is bool ? json['reported'] as bool : null,
  );

  static String? _string(Object? value) => value is String ? value : null;
}

/// Wire format of `ImagePageResponse`.
class ImagePageDto {
  final List<ImageItemDto>? items;
  final bool? hasMore;

  const ImagePageDto({this.items, this.hasMore});

  factory ImagePageDto.fromJson(Map<String, dynamic> json) {
    final items = json['items'];
    final hasMore = json['hasMore'];
    return ImagePageDto(
      items: items is List
          ? [
              for (final item in items)
                if (item is Map<String, dynamic>) ImageItemDto.fromJson(item),
            ]
          : null,
      hasMore: hasMore is bool ? hasMore : null,
    );
  }
}
