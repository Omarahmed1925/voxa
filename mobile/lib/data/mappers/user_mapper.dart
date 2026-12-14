import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/dto/user_dto.dart';
import 'package:voxa/domain/models/user.dart';

extension UserMapper on UserDto {
  User toUser() {
    final id = this.id;
    final email = this.email;
    final displayName = this.displayName;
    final parsedCreatedAt = createdAt == null
        ? null
        : DateTime.tryParse(createdAt!);
    if (id == null ||
        email == null ||
        displayName == null ||
        parsedCreatedAt == null) {
      throw const ServerException.invalidResponse();
    }
    return User(
      id: id,
      email: email,
      displayName: displayName,
      createdAt: parsedCreatedAt,
      // Missing (an older server): not agreed, so the app asks (fail closed).
      aiConsent: aiConsent ?? false,
    );
  }
}
