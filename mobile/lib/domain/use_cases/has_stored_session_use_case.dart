import 'package:voxa/domain/repositories/auth_repo.dart';

class HasStoredSessionUseCase {
  final AuthRepo authRepo;

  HasStoredSessionUseCase({required this.authRepo});

  Future<bool> invoke() => authRepo.hasStoredSession();
}
