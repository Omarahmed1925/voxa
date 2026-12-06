import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';

class RegisterUseCase {
  final AuthRepo authRepo;

  RegisterUseCase({required this.authRepo});

  Future<User> invoke(RegisterRequest request) => authRepo.register(request);
}
