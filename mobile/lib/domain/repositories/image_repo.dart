import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/gallery_image.dart';

/// The user's generated images and the image feature flag. Every failure is
/// an `AppException`.
abstract class ImageRepo {
  /// `GET /me/usage`: the flags now (stage 8 adds usage to the same call).
  Future<FeatureFlags> featureFlags();

  /// [before] is the id of the oldest image already held, or `null` for the
  /// newest page.
  Future<GalleryPage> images({String? before, required int size});
}
