/// Body of `POST /messages/{id}/report` and `/images/{id}/report`.
class ReportRequestDto {
  final String reason;
  final String? note;

  const ReportRequestDto({required this.reason, this.note});

  Map<String, dynamic> toJson() => {'reason': reason, 'note': ?note};

  /// The note is user data: never in logs.
  @override
  String toString() => 'ReportRequestDto(reason: $reason)';
}
