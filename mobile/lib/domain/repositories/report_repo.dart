import 'package:voxa/domain/models/content_report.dart';

/// Reports of AI output (spec 010). Every failure is an `AppException`.
abstract class ReportRepo {
  /// [note] is user data: never logged.
  Future<ReportOutcome> report(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  });
}
