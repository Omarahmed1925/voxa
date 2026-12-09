import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/usage_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/usage_repo_impl.dart';
import 'package:voxa/domain/models/usage.dart';

import '../../helpers/fakes.dart';

(UsageRepoImpl, StubAdapter) _repo(ResponseBody Function(RequestOptions) h) {
  final adapter = StubAdapter(h);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    UsageRepoImpl(
      remoteDataSource: UsageRemoteDataSourceImpl(
        webServices: WebServices(dio: dio),
      ),
    ),
    adapter,
  );
}

void main() {
  test('reads flags and counts with auth (GET /me/usage)', () async {
    final (repo, adapter) = _repo(
      (_) => jsonResponse(200, {
        'imageGenerationEnabled': true,
        'date': '2026-12-07',
        'resetsAt': '2026-12-08T00:00:00Z',
        'chat': {'used': 12, 'limit': 30},
        'image': {'used': 4, 'limit': 5},
      }),
    );
    final usage = await repo.usage();
    expect(usage.imageGenerationEnabled, isTrue);
    expect(usage.resetsAt, DateTime.utc(2026, 12, 8));
    expect(usage.chat, const UsageCount(used: 12, limit: 30));
    expect(usage.image, const UsageCount(used: 4, limit: 5));
    expect(usage.image!.nearLimit, isTrue);
    expect(usage.chat!.nearLimit, isFalse);
    final request = adapter.requests.single;
    expect(request.path, ApiEndpoints.usage);
    expect(request.method, 'GET');
    expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
  });

  test('a missing or odd flag is off (fail closed); odd counts are '
      'dropped', () async {
    for (final body in [
      <String, Object>{},
      {'imageGenerationEnabled': 'yes'},
      {
        'chat': {'used': -1, 'limit': 30},
        'image': {'used': '2', 'limit': 5},
        'resetsAt': 'soon',
      },
    ]) {
      final (repo, _) = _repo((_) => jsonResponse(200, body));
      final usage = await repo.usage();
      expect(usage.flags.imageGenerationEnabled, isFalse);
      expect(usage.chat, isNull);
      expect(usage.image, isNull);
      expect(usage.resetsAt, isNull);
    }
  });

  test('errors are AppExceptions', () async {
    final (repo, _) = _repo(
      (_) => jsonResponse(500, errorJson('INTERNAL_ERROR')),
    );
    await expectLater(repo.usage(), throwsA(isA<ServerException>()));
  });

  test('UsageCount states: near limit from 80 %, full, zero limit', () {
    expect(const UsageCount(used: 23, limit: 30).nearLimit, isFalse);
    expect(const UsageCount(used: 24, limit: 30).nearLimit, isTrue);
    expect(const UsageCount(used: 30, limit: 30).nearLimit, isFalse);
    expect(const UsageCount(used: 30, limit: 30).full, isTrue);
    expect(const UsageCount(used: 0, limit: 0).full, isTrue);
    expect(const UsageCount(used: 0, limit: 0).fraction, 1);
    expect(const UsageCount(used: 40, limit: 30).fraction, 1);
  });
}
