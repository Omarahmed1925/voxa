import 'package:voxa/data/dto/login_request_dto.dart';
import 'package:voxa/data/dto/register_request_dto.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';

/// Emails and names are trimmed here (the backend also lower-cases the email).
/// Passwords are sent exactly as typed.
extension LoginRequestMapper on LoginRequest {
  LoginRequestDto toLoginRequestDto() =>
      LoginRequestDto(email: email.trim(), password: password);
}

extension RegisterRequestMapper on RegisterRequest {
  RegisterRequestDto toRegisterRequestDto() => RegisterRequestDto(
    email: email.trim(),
    password: password,
    displayName: displayName.trim(),
  );
}
