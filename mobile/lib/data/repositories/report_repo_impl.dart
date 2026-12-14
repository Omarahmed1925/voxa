import 'package:voxa/data/data_sources/report_remote_data_source.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/repositories/report_repo.dart';

class ReportRepoImpl implements ReportRepo {
  final ReportRemoteDataSource remoteDataSource;

  ReportRepoImpl({required this.remoteDataSource});

  @override
  Future<ReportOutcome> report(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  }) => remoteDataSource.report(target, reason, note: note);
}
