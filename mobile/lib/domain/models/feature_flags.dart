/// Server switches read from `/me/usage`. [off] is the fail-closed default
/// while they load or when they could not be read.
class FeatureFlags {
  const FeatureFlags({required this.imageGenerationEnabled});

  static const FeatureFlags off = FeatureFlags(imageGenerationEnabled: false);

  final bool imageGenerationEnabled;

  @override
  bool operator ==(Object other) =>
      other is FeatureFlags &&
      other.imageGenerationEnabled == imageGenerationEnabled;

  @override
  int get hashCode => imageGenerationEnabled.hashCode;

  @override
  String toString() => 'FeatureFlags(images: $imageGenerationEnabled)';
}
