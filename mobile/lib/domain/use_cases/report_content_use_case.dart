import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/repositories/report_repo.dart';

class ReportContentUseCase {
  final ReportRepo reportRepo;

  ReportContentUseCase({required this.reportRepo});

  /// A blank [note] is not sent.
  Future<ReportOutcome> invoke(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  }) {
    final trimmed = note?.trim();
    return reportRepo.report(
      target,
      reason,
      note: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
  }
}
