import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/ai_consent_remote_data_source.dart';
import 'package:voxa/data/mappers/user_mapper.dart';
import 'package:voxa/domain/models/user.dart';

class AiConsentRemoteDataSourceImpl implements AiConsentRemoteDataSource {
  final WebServices webServices;

  AiConsentRemoteDataSourceImpl({required this.webServices});

  @override
  Future<User> agree(int version) =>
      apiCall(() async => (await webServices.agreeToAi(version)).toUser());
}
