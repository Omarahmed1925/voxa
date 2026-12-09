import 'package:voxa/domain/models/gallery_image.dart';

/// `/api/v1/me/usage` and `/api/v1/images`. Needs the access token (added by
/// the auth interceptor); failures are `AppException`s.
abstract class ImageRemoteDataSource {
  Future<GalleryPage> images({String? before, required int size});
}
