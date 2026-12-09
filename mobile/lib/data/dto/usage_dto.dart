/// Wire format of `UsageResponse`. Unknown fields (stage 8 counts and limits)
/// are ignored.
class UsageDto {
  final bool? imageGenerationEnabled;

  const UsageDto({this.imageGenerationEnabled});

  factory UsageDto.fromJson(Map<String, dynamic> json) {
    final enabled = json['imageGenerationEnabled'];
    return UsageDto(imageGenerationEnabled: enabled is bool ? enabled : null);
  }
}
