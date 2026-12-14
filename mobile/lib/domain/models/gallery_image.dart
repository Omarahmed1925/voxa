/// One generated image of the signed-in user. [prompt] is user data: never
/// logged. [url] is the relative API path of the bytes.
class GalleryImage {
  final String id;
  final String url;
  final String conversationId;
  final String prompt;
  final DateTime createdAt;

  /// The user reported this image (spec 010): the Gallery hides it behind a
  /// notice.
  final bool reported;

  const GalleryImage({
    required this.id,
    required this.url,
    required this.conversationId,
    required this.prompt,
    required this.createdAt,
    this.reported = false,
  });

  GalleryImage copyWith({bool? reported}) => GalleryImage(
    id: id,
    url: url,
    conversationId: conversationId,
    prompt: prompt,
    createdAt: createdAt,
    reported: reported ?? this.reported,
  );

  @override
  bool operator ==(Object other) =>
      other is GalleryImage &&
      other.id == id &&
      other.url == url &&
      other.conversationId == conversationId &&
      other.prompt == prompt &&
      other.createdAt == createdAt &&
      other.reported == reported;

  @override
  int get hashCode =>
      Object.hash(id, url, conversationId, prompt, createdAt, reported);

  @override
  String toString() => 'GalleryImage(id: $id)';
}

/// One page of the Gallery, newest first.
class GalleryPage {
  final List<GalleryImage> items;
  final bool hasMore;

  const GalleryPage({required this.items, required this.hasMore});
}
