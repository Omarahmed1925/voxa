import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/ai_consent_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/report_remote_data_source_impl.dart';
import 'package:voxa/data/dto/image_page_dto.dart';
import 'package:voxa/data/dto/message_dto.dart';
import 'package:voxa/data/dto/report_request_dto.dart';
import 'package:voxa/data/dto/user_dto.dart';
import 'package:voxa/data/mappers/image_mapper.dart';
import 'package:voxa/data/mappers/message_mapper.dart';
import 'package:voxa/data/mappers/user_mapper.dart';
import 'package:voxa/data/repositories/ai_consent_repo_impl.dart';
import 'package:voxa/data/repositories/report_repo_impl.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/use_cases/report_content_use_case.dart';

import '../../helpers/fakes.dart';

WebServices _web(StubAdapter adapter) => WebServices(
  dio: Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor()),
);

Map<String, Object?> _report() => {
  'id': 'r1',
  'kind': 'REPLY',
  'reason': 'OFFENSIVE',
  'status': 'OPEN',
  'createdAt': '2026-12-13T10:00:00Z',
};

void main() {
  group('reports (spec 010)', () {
    test('a message report: POST /messages/{id}/report with auth, reason and '
        'trimmed note; 201 is new, 200 is an earlier report', () async {
      var status = 201;
      final adapter = StubAdapter((_) => jsonResponse(status, _report()));
      final useCase = ReportContentUseCase(
        reportRepo: ReportRepoImpl(
          remoteDataSource: ReportRemoteDataSourceImpl(
            webServices: _web(adapter),
          ),
        ),
      );

      final first = await useCase.invoke(
        const ReportedMessage('m 1'),
        ReportReason.offensive,
        note: '  rude  ',
      );
      expect(first.alreadyReported, isFalse);
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/messages/m%201/report');
      expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
      expect(request.data, {'reason': 'OFFENSIVE', 'note': 'rude'});

      status = 200;
      final again = await useCase.invoke(
        const ReportedImage('i1'),
        ReportReason.other,
        note: '   ',
      );
      expect(again.alreadyReported, isTrue);
      expect(adapter.requests.last.path, '/api/v1/images/i1/report');
      // A blank note is not sent.
      expect(adapter.requests.last.data, {'reason': 'OTHER'});
    });

    test('errors are AppExceptions with the server code', () async {
      final adapter = StubAdapter(
        (_) => jsonResponse(404, {
          'code': 'MESSAGE_NOT_FOUND',
          'message': 'Message not found.',
          'timestamp': '2026-12-13T10:00:00Z',
        }),
      );
      final repo = ReportRepoImpl(
        remoteDataSource: ReportRemoteDataSourceImpl(
          webServices: _web(adapter),
        ),
      );
      await expectLater(
        repo.report(const ReportedMessage('m1'), ReportReason.sexual),
        throwsA(
          isA<ServerException>().having(
            (e) => e.code,
            'code',
            ApiErrorCodes.messageNotFound,
          ),
        ),
      );
    });

    test('the request DTO never prints the note', () {
      const dto = ReportRequestDto(reason: 'OTHER', note: 'SENTINEL-NOTE');
      expect(dto.toString(), isNot(contains('SENTINEL')));
      expect(jsonEncode(dto.toJson()), contains('SENTINEL-NOTE'));
    });
  });

  group('AI consent (spec 010)', () {
    test(
      'POST /me/ai-consent with the version; the user comes back agreed',
      () async {
        final adapter = StubAdapter(
          (_) => jsonResponse(200, {...userJson(), 'aiConsent': true}),
        );
        final repo = AiConsentRepoImpl(
          remoteDataSource: AiConsentRemoteDataSourceImpl(
            webServices: _web(adapter),
          ),
        );
        final user = await repo.agree(1);
        expect(user.aiConsent, isTrue);
        final request = adapter.requests.single;
        expect(request.path, '/api/v1/me/ai-consent');
        expect(request.data, {'version': 1});
        expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
      },
    );

    test('a missing or odd aiConsent is "not agreed" (fail closed)', () {
      for (final value in [null, 'true', 1]) {
        final user = UserDto.fromJson({...userJson(), 'aiConsent': value})
            .toUser();
        expect(user.aiConsent, isFalse, reason: '$value');
      }
    });
  });

  test('reported flags are read from messages and gallery items', () {
    final message = MessageDto.fromJson({
      'id': 'm1',
      'role': 'ASSISTANT',
      'type': 'TEXT',
      'content': 'x',
      'createdAt': '2026-12-13T10:00:00Z',
      'reported': true,
    }).toMessage();
    expect(message.reported, isTrue);
    final older = MessageDto.fromJson({
      'id': 'm2',
      'role': 'ASSISTANT',
      'content': 'x',
      'createdAt': '2026-12-13T10:00:00Z',
    }).toMessage();
    expect(older.reported, isFalse);
    final image = ImageItemDto.fromJson({
      'id': 'i1',
      'url': '/api/v1/images/3f1c9a52-7d0e-4b6a-9c21-5e8f0a1b2c3d',
      'conversationId': 'c1',
      'prompt': 'a fox',
      'createdAt': '2026-12-13T10:00:00Z',
      'reported': true,
    }).toGalleryImage();
    expect(image.reported, isTrue);
  });
}
