import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/images/app_image_cache_manager.dart';
import 'package:voxa/data/images/dio_image_file_service.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/presentation/images/image_viewer.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/screens/gallery_screen.dart';
import 'package:voxa/widgets/api_image.dart';

import '../helpers/capture_errors.dart';
import '../helpers/fakes.dart';
import '../helpers/image_fakes.dart';
import '../helpers/widget_harness.dart';

/// Spec 007 AC29 (log follow-up): the image paths, through the real Dio
/// stack (auth, error mapping, the debug logger) down to a stub server, log
/// no prompt, no image bytes and no token. The stub is worst case: its
/// errors echo the prompt.
const _prompt = 'SENTINEL-PROMPT-7c1 a fox';
const _access = 'eyJhbGciOiJIUzI1NiJ9.private-access.sig';
final Uint8List _bytes = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  ...utf8.encode('SENTINEL-BYTES-42'),
]);
final List<String> _secrets = [
  _prompt,
  'SENTINEL-PROMPT',
  'SENTINEL-BYTES',
  base64Encode(_bytes),
  _access,
];

Map<String, dynamic> _message(String id, String role, String type) => {
  'id': id,
  'role': role,
  'type': type,
  'content': _prompt,
  if (type == 'IMAGE') 'imageUrl': imagePath(1),
  'createdAt': '2026-12-07T10:00:00Z',
};

class _StubServer {
  int pages = 0;

  ResponseBody handle(RequestOptions options) {
    final path = options.path;
    if (path == ApiEndpoints.usage) {
      return jsonResponse(200, {'imageGenerationEnabled': true});
    }
    if (path == ApiEndpoints.images) {
      if (pages++ == 0) {
        return jsonResponse(
          500,
          errorJson('INTERNAL_ERROR', 'failed: $_prompt'),
        );
      }
      return jsonResponse(200, {
        'items': [
          {
            'id': imageId(1),
            'url': imagePath(1),
            'conversationId': 'c1',
            'prompt': _prompt,
            'createdAt': '2026-12-07T10:00:00Z',
          },
        ],
        'hasMore': false,
      });
    }
    if (path == imagePath(1)) {
      return ResponseBody(
        Stream.value(_bytes),
        200,
        headers: {
          Headers.contentTypeHeader: ['image/png'],
        },
      );
    }
    if (path == ApiEndpoints.messages('c1')) {
      return jsonResponse(200, {'items': <Object>[], 'hasMore': false});
    }
    if (path == ApiEndpoints.assistStream('c1')) {
      final done = jsonEncode({
        'userMessage': _message('u1', 'USER', 'TEXT'),
        'assistantMessage': _message('a1', 'ASSISTANT', 'IMAGE'),
        'conversation': {
          'id': 'c1',
          'title': _prompt,
          'createdAt': '2026-12-07T10:00:00Z',
          'updatedAt': '2026-12-07T10:00:01Z',
        },
      });
      return ResponseBody.fromString(
        'event:pending\ndata:{"type":"IMAGE"}\n\n:keepalive\n\n'
        'event:done\ndata:$done\n\n',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/event-stream'],
        },
      );
    }
    return jsonResponse(404, errorJson('NOT_FOUND', 'no $_prompt'));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(AppMotion.tokens.short);
  }
}

void main() {
  late ui.Image solid;

  setUpAll(() async {
    solid = await createTestImage(width: 8, height: 8);
  });

  testWidgets('Gallery, viewer, image fetch and an image turn log no prompt, '
      'bytes or token', (tester) async {
    final server = _StubServer();
    final images = FakeImages(image: solid);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(
          InMemoryTokenStorage(accessToken: _access, refreshToken: 'r'),
        ),
        refreshDioProvider.overrideWith(
          (ref) =>
              DioFactory.createRefreshClient(baseUrl: 'http://stub.test')
                ..httpClientAdapter = StubAdapter(server.handle),
        ),
        dioProvider.overrideWith(
          (ref) => DioFactory.create(
            baseUrl: 'http://stub.test',
            refreshClient: ref.watch(refreshDioProvider),
            tokenStorage: ref.watch(tokenStorageProvider),
            sessionEvents: ref.watch(sessionEventsProvider),
          )..httpClientAdapter = StubAdapter(server.handle),
        ),
        // Rendering uses test images (no codec in the fake clock); the bytes
        // themselves go through the real cache manager below.
        ...images.overrides,
        fixedFlags(true),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: AppRoutes.gallery,
      routes: [
        GoRoute(
          path: AppRoutes.gallery,
          builder: (_, _) => const GalleryScreen(),
        ),
        GoRoute(
          path: AppRoutes.chat,
          builder: (_, _) => const Scaffold(body: Text('chat')),
        ),
      ],
    );
    addTearDown(router.dispose);

    final logs = await captureErrors(() async {
      await pumpThemed(
        tester,
        const SizedBox(),
        router: router,
        wrap: (app) =>
            UncontrolledProviderScope(container: container, child: app),
      );
      await _settle(tester);
      // First page fails (its message echoes the prompt), Retry loads.
      expect(find.text(GalleryScreen.errorTitle), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      await tester.tap(find.byType(ApiImage).first);
      await _settle(tester);
      expect(find.byType(ImageViewer), findsOneWidget);

      // An image turn on the one send path.
      final chat = chatViewModelProvider('c1');
      container.listen(chat, (_, _) {});
      await _settle(tester);
      unawaited(container.read(chat.notifier).send(_prompt));
      await _settle(tester);
      final state = container.read(chat).requireValue;
      expect(state.messages.last.isImage, isTrue);

      // As a developer might log them.
      debugPrint('state: $state ${state.messages} ${state.pending}');
      debugPrint('event: ${const ChatStreamImagePending()}');
      debugPrint('image: ${galleryImage(1, prompt: _prompt)}');
    });

    expect(logs.all, contains('*** DioException ***'));
    expect(logs.all, contains(ApiEndpoints.assistStream('c1')));
    expectNoSecrets(logs.all, _secrets);
  });

  test('image bytes through the real file service and cache log no bytes, '
      'prompt or token', () async {
    final server = _StubServer();
    final dio = DioFactory.create(
      baseUrl: 'http://stub.test',
      refreshClient: DioFactory.createRefreshClient(baseUrl: 'http://stub.test')
        ..httpClientAdapter = StubAdapter(server.handle),
      tokenStorage: InMemoryTokenStorage(
        accessToken: _access,
        refreshToken: 'r',
      ),
      sessionEvents: SessionEvents(),
    )..httpClientAdapter = StubAdapter(server.handle);
    final logs = await captureErrors(() async {
      final cache = AppImageCacheManager.inMemory(
        fileService: DioImageFileService(dio, baseUrl: 'http://stub.test'),
      );
      final file = await cache.getSingleFile('http://stub.test${imagePath(1)}');
      expect(await file.readAsBytes(), _bytes);
      // A path that is not an image of this API: refused, nothing fetched.
      await expectLater(
        cache.getSingleFile('http://stub.test/api/v1/me'),
        throwsA(anything),
      );
    });
    expect(logs.all, contains(imagePath(1)));
    expectNoSecrets(logs.all, _secrets);
  });

  test('negative control: a logged prompt fails the same assertion', () async {
    final logs = await captureErrors(() async {
      debugPrint('Creating image for $_prompt');
    });
    expect(
      () => expectNoSecrets(logs.all, _secrets),
      throwsA(isA<TestFailure>()),
    );
  });
}
