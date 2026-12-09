import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/image_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/image_repo_impl.dart';
import 'package:voxa/domain/models/feature_flags.dart';

import '../../helpers/fakes.dart';
import '../../helpers/image_fakes.dart';

(ImageRepoImpl, StubAdapter) _repo(ResponseBody Function(RequestOptions) h) {
  final adapter = StubAdapter(h);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    ImageRepoImpl(
      remoteDataSource: ImageRemoteDataSourceImpl(
        webServices: WebServices(dio: dio),
      ),
    ),
    adapter,
  );
}

Map<String, dynamic> _item(int n, {String? url}) => {
  'id': imageId(n),
  'url': url ?? imagePath(n),
  'conversationId': 'c1',
  'prompt': 'A fox $n',
  'createdAt': '2026-12-07T10:00:00Z',
};

void main() {
  group('feature flags (GET /me/usage)', () {
    test('reads the flag with auth; on and off', () async {
      for (final enabled in [true, false]) {
        final (repo, adapter) = _repo(
          (_) => jsonResponse(200, {'imageGenerationEnabled': enabled}),
        );
        final flags = await repo.featureFlags();
        expect(flags.imageGenerationEnabled, enabled);
        final request = adapter.requests.single;
        expect(request.path, ApiEndpoints.usage);
        expect(request.method, 'GET');
        expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
      }
    });

    test('a missing or odd flag is off (fail closed); stage 8 fields are '
        'ignored', () async {
      for (final body in [
        <String, Object>{},
        {'imageGenerationEnabled': 'yes'},
        {'imagesToday': 3},
      ]) {
        final (repo, _) = _repo((_) => jsonResponse(200, body));
        expect(await repo.featureFlags(), FeatureFlags.off);
      }
    });

    test('errors are AppExceptions', () async {
      final (repo, _) = _repo(
        (_) => jsonResponse(500, errorJson('INTERNAL_ERROR')),
      );
      await expectLater(repo.featureFlags(), throwsA(isA<ServerException>()));
    });
  });

  group('gallery (GET /images)', () {
    test('first page: size only, mapped newest first', () async {
      final (repo, adapter) = _repo(
        (_) => jsonResponse(200, {
          'items': [_item(1), _item(2)],
          'hasMore': true,
        }),
      );
      final page = await repo.images(size: 30);
      final request = adapter.requests.single;
      expect(request.path, ApiEndpoints.images);
      expect(request.queryParameters, {'size': 30});
      expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
      expect(page.items.map((i) => i.id), [imageId(1), imageId(2)]);
      expect(page.items.first.url, imagePath(1));
      expect(page.items.first.prompt, 'A fox 1');
      expect(page.hasMore, isTrue);
    });

    test('next page sends before', () async {
      final (repo, adapter) = _repo(
        (_) => jsonResponse(200, {'items': <Object>[], 'hasMore': false}),
      );
      await repo.images(before: imageId(9), size: 30);
      expect(adapter.requests.single.queryParameters, {
        'size': 30,
        'before': imageId(9),
      });
    });

    test('an item whose URL is not an image path of this API is rejected '
        '(the token never goes elsewhere)', () async {
      for (final url in [
        'https://elsewhere.test/api/v1/images/${imageId(1)}',
        '/api/v1/images/../me',
        '/uploads/x.png',
      ]) {
        final (repo, _) = _repo(
          (_) => jsonResponse(200, {
            'items': [_item(1, url: url)],
            'hasMore': false,
          }),
        );
        await expectLater(
          repo.images(size: 30),
          throwsA(isA<ServerException>()),
          reason: url,
        );
      }
    });

    test('a page without hasMore is an invalid response', () async {
      final (repo, _) = _repo((_) => jsonResponse(200, {'items': <Object>[]}));
      await expectLater(repo.images(size: 30), throwsA(isA<ServerException>()));
    });
  });
}
