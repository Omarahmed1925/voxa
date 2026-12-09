import 'package:voxa/domain/models/gallery_image.dart';

/// The user's generated images and the image feature flag. Every failure is
/// an `AppException`.
abstract class ImageRepo {
  /// [before] is the id of the oldest image already held, or `null` for the
  /// newest page.
  Future<GalleryPage> images({String? before, required int size});
}
