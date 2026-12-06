import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/dto/auth_response_dto.dart';
import 'package:voxa/data/mappers/user_mapper.dart';
import 'package:voxa/domain/models/auth_session.dart';

extension AuthSessionMapper on AuthResponseDto {
  AuthSession toAuthSession() {
    final accessToken = this.accessToken;
    final refreshToken = this.refreshToken;
    final user = this.user;
    if (accessToken == null || refreshToken == null || user == null) {
      throw const ServerException.invalidResponse();
    }
    return AuthSession(
      user: user.toUser(),
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }
}
