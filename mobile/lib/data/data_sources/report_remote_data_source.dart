import 'package:voxa/domain/models/content_report.dart';

/// The report endpoints. Need the access token; failures are `AppException`s.
abstract class ReportRemoteDataSource {
  Future<ReportOutcome> report(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  });
}
