import 'dart:async';

import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/ai_consent_repo.dart';
import 'package:voxa/domain/repositories/report_repo.dart';

/// One report call as the repository saw it.
typedef ReportCall = ({ReportTarget target, ReportReason reason, String? note});

/// In-memory reports: records every call; [onReport] decides the answer
/// (default: a new report).
class FakeReportRepo implements ReportRepo {
  final List<ReportCall> calls = [];
  Future<ReportOutcome> Function(int attempt)? onReport;

  @override
  Future<ReportOutcome> report(
    ReportTarget target,
    ReportReason reason, {
    String? note,
  }) {
    calls.add((target: target, reason: reason, note: note));
    final hook = onReport;
    if (hook != null) return hook(calls.length);
    return Future.value(const ReportOutcome(alreadyReported: false));
  }
}

/// The consent endpoint: records the versions agreed to; [onAgree] decides.
class FakeAiConsentRepo implements AiConsentRepo {
  FakeAiConsentRepo(this.user);

  final User user;
  final List<int> versions = [];
  Future<User> Function(int attempt)? onAgree;

  @override
  Future<User> agree(int version) {
    versions.add(version);
    final hook = onAgree;
    if (hook != null) return hook(versions.length);
    return Future.value(user.copyWith(aiConsent: true));
  }
}
