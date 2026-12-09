import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/images/app_image_cache_manager.dart';
import 'package:voxa/data/images/dio_image_file_service.dart';

import '../../helpers/fakes.dart';
import '../../helpers/image_fakes.dart';

const _base = 'http://backend.test';
final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);

ResponseBody _image({String type = 'image/png'}) => ResponseBody(
  Stream.value(_png),
  200,
  headers: {
    Headers.contentTypeHeader: [type],
    'etag': ['"${imageId(1)}"'],
  },
);

class _Harness {
  _Harness(
    ResponseBody Function(RequestOptions) main, {
    ResponseBody Function(RequestOptions)? refresh,
  }) : storage = InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1') {
    adapter = StubAdapter(main);
    refreshAdapter = StubAdapter(
      refresh ?? (_) => jsonResponse(401, errorJson('TOKEN_INVALID')),
    );
    final dio = DioFactory.create(
      baseUrl: _base,
      refreshClient: DioFactory.createRefreshClient(
        baseUrl: _base,
        logPrint: logs.add,
      )..httpClientAdapter = refreshAdapter,
      tokenStorage: storage,
      sessionEvents: SessionEvents(),
      logPrint: logs.add,
    )..httpClientAdapter = adapter;
    service = DioImageFileService(dio, baseUrl: _base);
  }

  final InMemoryTokenStorage storage;
  final List<Object> logs = [];
  late final StubAdapter adapter;
  late final StubAdapter refreshAdapter;
  late final DioImageFileService service;
}

Future<List<int>> _bytes(Stream<List<int>> s) async =>
    (await s.toList()).expand((c) => c).toList();

void main() {
  test('fetches an image path through the app Dio: the auth interceptor adds '
      'the bearer; the URL and cache key hold no token', () async {
    final h = _Harness((_) => _image());
    final response = await h.service.get('$_base${imagePath(1)}');
    final request = h.adapter.requests.single;
    expect(request.path, imagePath(1));
    expect(request.headers['Authorization'], 'Bearer A1');
    expect(request.uri.toString(), isNot(contains('A1')));
    expect(response.statusCode, 200);
    expect(await _bytes(response.content), _png);
    expect(response.fileExtension, '.png');
    expect(response.eTag, '"${imageId(1)}"');
    expect(
      response.validTill.isAfter(DateTime.now().add(const Duration(days: 300))),
      isTrue,
    );
  });

  test('the stored type decides the file extension', () async {
    for (final (type, ext) in [
      ('image/jpeg', '.jpg'),
      ('image/webp', '.webp'),
      ('image/png', '.png'),
    ]) {
      final h = _Harness((_) => _image(type: type));
      expect((await h.service.get('$_base${imagePath(1)}')).fileExtension, ext);
    }
  });

  test('anything but an image path of this API is never fetched (no token '
      'leaves the app)', () async {
    final h = _Harness((_) => _image());
    for (final url in [
      'https://elsewhere.test${imagePath(1)}',
      '$_base/api/v1/me',
      '$_base/api/v1/images/not-a-uuid',
    ]) {
      final response = await h.service.get(url);
      expect(response.statusCode, 404, reason: url);
    }
    expect(h.adapter.requests, isEmpty);
  });

  test('an expired token is refreshed and the image fetched again', () async {
    var calls = 0;
    final h = _Harness(
      (options) => calls++ == 0
          ? jsonResponse(401, errorJson('TOKEN_EXPIRED'))
          : _image(),
      refresh: (_) =>
          jsonResponse(200, authJson(accessToken: 'A2', refreshToken: 'R2')),
    );
    final response = await h.service.get('$_base${imagePath(1)}');
    expect(response.statusCode, 200);
    expect(h.adapter.requests.last.headers['Authorization'], 'Bearer A2');
  });

  test('the image cache serves bytes from the service and empties on '
      'request; nothing is logged but the path', () async {
    final h = _Harness((_) => _image());
    final cache = AppImageCacheManager.inMemory(fileService: h.service);
    final file = await cache.getSingleFile('$_base${imagePath(1)}');
    expect(await file.readAsBytes(), _png);
    await cache.getSingleFile('$_base${imagePath(1)}');
    expect(h.adapter.requests, hasLength(1), reason: 'second read is cached');
    await cache.emptyCache();
    final logged = h.logs.join('\n');
    expect(logged, isNot(contains('A1')));
    expect(logged, isNot(contains(base64Encode(_png))));
  });
}
