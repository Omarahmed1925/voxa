import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';

class GetCurrentUserUseCase {
  final AuthRepo authRepo;

  GetCurrentUserUseCase({required this.authRepo});

  Future<User> invoke() => authRepo.getCurrentUser();
}
