/// Wire format of `GET /api/v1/health`. Fields are nullable: the mapper decides
/// what is required, so a malformed body is reported once, in one place.
class HealthResponseDto {
  final String? status;
  final String? version;
  final String? time;

  const HealthResponseDto({this.status, this.version, this.time});

  factory HealthResponseDto.fromJson(Map<String, dynamic> json) {
    return HealthResponseDto(
      status: _stringOrNull(json['status']),
      version: _stringOrNull(json['version']),
      time: _stringOrNull(json['time']),
    );
  }

  static String? _stringOrNull(Object? value) => value is String ? value : null;
}
