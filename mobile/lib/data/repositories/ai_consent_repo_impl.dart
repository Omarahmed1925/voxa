import 'package:voxa/data/data_sources/ai_consent_remote_data_source.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/ai_consent_repo.dart';

class AiConsentRepoImpl implements AiConsentRepo {
  final AiConsentRemoteDataSource remoteDataSource;

  AiConsentRepoImpl({required this.remoteDataSource});

  @override
  Future<User> agree(int version) => remoteDataSource.agree(version);
}
