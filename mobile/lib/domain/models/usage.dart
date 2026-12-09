import 'package:voxa/domain/models/feature_flags.dart';

/// Used and allowed today for one kind.
class UsageCount {
  const UsageCount({required this.used, required this.limit});

  final int used;
  final int limit;

  /// Nothing left today (also when the limit is 0).
  bool get full => used >= limit;

  /// At least 80 % used but not full: the bar warns.
  bool get nearLimit => !full && limit > 0 && used * 5 >= limit * 4;

  /// 0..1 for a progress bar.
  double get fraction => limit <= 0 ? 1 : (used / limit).clamp(0, 1);

  @override
  bool operator ==(Object other) =>
      other is UsageCount && other.used == used && other.limit == limit;

  @override
  int get hashCode => Object.hash(used, limit);

  @override
  String toString() => 'UsageCount($used/$limit)';
}

/// `GET /me/usage`: the image flag and today's counts (UTC day). Counts are
/// `null` when the server did not send them.
class Usage {
  const Usage({
    required this.imageGenerationEnabled,
    this.resetsAt,
    this.chat,
    this.image,
  });

  /// Signed out, or not read yet: images off, no counts (fail closed).
  static const Usage none = Usage(imageGenerationEnabled: false);

  final bool imageGenerationEnabled;

  /// The next 00:00 UTC, when the counts start again.
  final DateTime? resetsAt;
  final UsageCount? chat;
  final UsageCount? image;

  FeatureFlags get flags =>
      FeatureFlags(imageGenerationEnabled: imageGenerationEnabled);

  /// No chat replies left today.
  bool get chatFull => chat?.full ?? false;

  /// No images left today (only meaningful with images on).
  bool get imageFull => image?.full ?? false;

  @override
  bool operator ==(Object other) =>
      other is Usage &&
      other.imageGenerationEnabled == imageGenerationEnabled &&
      other.resetsAt == resetsAt &&
      other.chat == chat &&
      other.image == image;

  @override
  int get hashCode =>
      Object.hash(imageGenerationEnabled, resetsAt, chat, image);

  /// Counts are not identity data, but they are kept out of logs anyway.
  @override
  String toString() => 'Usage(images: $imageGenerationEnabled)';
}

/// The next 00:00 UTC after [now]: when daily counts start again, if the
/// server did not say.
DateTime nextUtcMidnight(DateTime now) {
  final utc = now.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day + 1);
}
