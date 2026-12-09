/// Wire format of `UsageResponse`. Every field is optional on the wire; the
/// mapper decides what a missing one means. Unknown fields are ignored.
class UsageDto {
  final bool? imageGenerationEnabled;
  final String? resetsAt;
  final UsageCountDto? chat;
  final UsageCountDto? image;

  const UsageDto({
    this.imageGenerationEnabled,
    this.resetsAt,
    this.chat,
    this.image,
  });

  factory UsageDto.fromJson(Map<String, dynamic> json) {
    final enabled = json['imageGenerationEnabled'];
    final resetsAt = json['resetsAt'];
    return UsageDto(
      imageGenerationEnabled: enabled is bool ? enabled : null,
      resetsAt: resetsAt is String ? resetsAt : null,
      chat: UsageCountDto.tryParse(json['chat']),
      image: UsageCountDto.tryParse(json['image']),
    );
  }
}

class UsageCountDto {
  final int used;
  final int limit;

  const UsageCountDto({required this.used, required this.limit});

  /// `null` unless both numbers are present and not negative.
  static UsageCountDto? tryParse(Object? json) {
    if (json is! Map) return null;
    final used = json['used'];
    final limit = json['limit'];
    if (used is! int || limit is! int || used < 0 || limit < 0) return null;
    return UsageCountDto(used: used, limit: limit);
  }
}
