import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source.dart';
import 'package:voxa/data/dto/delete_account_request_dto.dart';
import 'package:voxa/data/dto/refresh_token_request_dto.dart';
import 'package:voxa/data/mappers/auth_request_mapper.dart';
import 'package:voxa/data/mappers/auth_session_mapper.dart';
import 'package:voxa/data/mappers/user_mapper.dart';
import 'package:voxa/domain/models/auth_session.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final WebServices webServices;

  AuthRemoteDataSourceImpl({required this.webServices});

  @override
  Future<AuthSession> register(RegisterRequest request) => apiCall(
    () async =>
        (await webServices.register(request.toRegisterRequestDto()))
            .toAuthSession(),
  );

  @override
  Future<AuthSession> login(LoginRequest request) => apiCall(
    () async =>
        (await webServices.login(request.toLoginRequestDto())).toAuthSession(),
  );

  @override
  Future<void> logout(String refreshToken) => apiCall(
    () =>
        webServices.logout(RefreshTokenRequestDto(refreshToken: refreshToken)),
  );

  @override
  Future<User> getCurrentUser() =>
      apiCall(() async => (await webServices.getMe()).toUser());

  @override
  Future<void> deleteAccount(String password) => apiCall(
    () => webServices.deleteMe(DeleteAccountRequestDto(password: password)),
  );
}
