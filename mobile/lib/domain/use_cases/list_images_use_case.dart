import 'package:voxa/domain/models/gallery_image.dart';
import 'package:voxa/domain/repositories/image_repo.dart';

class ListImagesUseCase {
  final ImageRepo imageRepo;

  ListImagesUseCase({required this.imageRepo});

  Future<GalleryPage> invoke({String? before, required int size}) =>
      imageRepo.images(before: before, size: size);
}
