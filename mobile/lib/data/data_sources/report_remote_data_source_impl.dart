import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/report_remote_data_source.dart';
import 'package:voxa/data/dto/report_request_dto.dart';
import 'package:voxa/domain/models/content_report.dart';

class ReportRemoteDataSourceImpl implements ReportRemoteDataSource {
  final WebServices webServices;

  ReportRemoteDataSourceImpl({required this.webServices});

  @override
  Future<ReportOutcome> report(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  }) => apiCall(() async {
    final request = ReportRequestDto(reason: reason.wire, note: note);
    final created = switch (target) {
      ReportedMessage(:final id) => await webServices.reportMessage(
        id,
        request,
      ),
      ReportedImage(:final id) => await webServices.reportImage(id, request),
    };
    return ReportOutcome(alreadyReported: !created);
  });
}
