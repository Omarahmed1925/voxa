import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The disk cache of generated images (cached_network_image's store). Keys are
/// the image URLs, which hold no token; the cache is emptied on logout so the
/// next account never sees the previous one's images.
class AppImageCacheManager extends CacheManager with ImageCacheManager {
  AppImageCacheManager({required FileService fileService})
    : super(
        Config(
          key,
          fileService: fileService,
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 300,
        ),
      );

  /// Tests: no database and no files on disk.
  AppImageCacheManager.inMemory({required FileService fileService})
    : super(
        Config(
          key,
          fileService: fileService,
          repo: NonStoringObjectProvider(),
          fileSystem: MemoryCacheSystem(),
        ),
      );

  static const String key = 'voxaImages';
}
