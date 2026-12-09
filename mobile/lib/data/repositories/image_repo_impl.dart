import 'package:voxa/data/data_sources/image_remote_data_source.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/domain/repositories/image_repo.dart';

/// Remote only. The image bytes themselves are cached by the image cache
/// manager (`data/images/`), not here.
class ImageRepoImpl implements ImageRepo {
  final ImageRemoteDataSource remoteDataSource;

  ImageRepoImpl({required this.remoteDataSource});

  @override
  Future<FeatureFlags> featureFlags() => remoteDataSource.featureFlags();

  @override
  Future<GalleryPage> images({String? before, required int size}) =>
      remoteDataSource.images(before: before, size: size);
}
