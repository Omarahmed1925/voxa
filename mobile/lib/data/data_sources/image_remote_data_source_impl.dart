import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/image_remote_data_source.dart';
import 'package:voxa/data/mappers/image_mapper.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/gallery_image.dart';

class ImageRemoteDataSourceImpl implements ImageRemoteDataSource {
  final WebServices webServices;

  ImageRemoteDataSourceImpl({required this.webServices});

  @override
  Future<FeatureFlags> featureFlags() =>
      apiCall(() async => (await webServices.getUsage()).toFeatureFlags());

  @override
  Future<GalleryPage> images({String? before, required int size}) => apiCall(
    () async => (await webServices.getImages(
      before: before,
      size: size,
    )).toGalleryPage(),
  );
}
