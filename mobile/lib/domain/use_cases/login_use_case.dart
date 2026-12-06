import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';

class LoginUseCase {
  final AuthRepo authRepo;

  LoginUseCase({required this.authRepo});

  Future<User> invoke(LoginRequest request) => authRepo.login(request);
}
