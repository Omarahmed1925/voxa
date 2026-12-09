import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';

/// Fetches image bytes for the image cache through the app's [Dio], so the
/// [AuthInterceptor] adds the bearer token (and refreshes an expired one) on
/// the way out. The token is never part of the URL or the cache key, and no
/// other class reads it. Only image paths of this API are fetched: the token
/// is never sent anywhere else. Nothing here logs.
class DioImageFileService extends FileService {
  DioImageFileService(this._dio, {required this.baseUrl});

  final Dio _dio;

  /// The API origin the cache keys start with (`AppConfig.apiBaseUrl`).
  final String baseUrl;

  /// The image endpoint answers `private, max-age=31536000, immutable`.
  static const Duration defaultValidity = Duration(days: 365);

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final path = url.startsWith(baseUrl) ? url.substring(baseUrl.length) : url;
    if (!ApiEndpoints.isImagePath(path)) {
      return const _Rejected();
    }
    final response = await _dio.get<ResponseBody>(
      path,
      options: Options(
        responseType: ResponseType.stream,
        extra: {AuthInterceptor.requiresAuth: true},
        // Images are fetched again by GET (idempotent): a replay after a
        // refresh is always safe.
        receiveTimeout: imageReceiveTimeout,
      ),
    );
    final body = response.data;
    if (body == null) return const _Rejected();
    return _DioImageResponse(
      body,
      response.statusCode ?? 200,
      response.headers.value(Headers.contentTypeHeader),
      response.headers.value('etag'),
    );
  }

  static const Duration imageReceiveTimeout = Duration(seconds: 30);
}

class _DioImageResponse implements FileServiceResponse {
  _DioImageResponse(this._body, this.statusCode, this._contentType, this.eTag);

  final ResponseBody _body;
  final String? _contentType;

  @override
  final int statusCode;

  @override
  final String? eTag;

  @override
  Stream<List<int>> get content => _body.stream;

  @override
  int? get contentLength =>
      _body.contentLength < 0 ? null : _body.contentLength;

  @override
  DateTime get validTill =>
      DateTime.now().add(DioImageFileService.defaultValidity);

  /// From the stored type the server sends (never the URL).
  @override
  String get fileExtension => switch (_contentType?.split(';').first.trim()) {
    'image/jpeg' => '.jpg',
    'image/webp' => '.webp',
    _ => '.png',
  };
}

/// Not an image path of this API: nothing is fetched.
class _Rejected implements FileServiceResponse {
  const _Rejected();

  @override
  Stream<List<int>> get content => const Stream.empty();

  @override
  int? get contentLength => 0;

  @override
  int get statusCode => 404;

  @override
  DateTime get validTill => DateTime.now();

  @override
  String? get eTag => null;

  @override
  String get fileExtension => '.png';
}
