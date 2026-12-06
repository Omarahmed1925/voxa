import 'package:voxa/domain/repositories/auth_repo.dart';

class LogoutUseCase {
  final AuthRepo authRepo;

  LogoutUseCase({required this.authRepo});

  Future<void> invoke() => authRepo.logout();
}
