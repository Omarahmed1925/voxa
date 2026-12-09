import 'package:voxa/domain/repositories/auth_repo.dart';

class DeleteAccountUseCase {
  final AuthRepo authRepo;

  DeleteAccountUseCase({required this.authRepo});

  Future<void> invoke(String password) => authRepo.deleteAccount(password);
}
