import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';

import '../../helpers/chat_fakes.dart';
import '../../helpers/image_fakes.dart';

/// Spec 007 AC22, AC27, AC28: the one send path (`/assist/stream`) with an
/// image reply.
void main() {
  late FakeChatRemoteDataSource remote;
  late ProviderContainer container;
  late StreamController<ChatStreamEvent> wire;
  final provider = chatViewModelProvider('c1');

  Future<void> load() async {
    remote = FakeChatRemoteDataSource();
    container = ProviderContainer(
      overrides: [
        chatRemoteDataSourceProvider.overrideWithValue(remote),
        fixedFlags(true),
      ],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    remote.onStream = (_, _) {
      wire = StreamController<ChatStreamEvent>();
      return wire.stream;
    };
  }

  ChatViewModel vm() => container.read(provider.notifier);
  ChatState state() => container.read(provider).requireValue;

  Future<void> flush() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('pending IMAGE: "creating" replaces the thinking state; done stores '
      'the IMAGE message', () async {
    await load();
    final sending = vm().send('Draw a fox');
    await flush();
    expect(state().creatingImage, isFalse);
    wire.add(const ChatStreamImagePending());
    await flush();
    expect(state().pending.single.phase, PendingPhase.creatingImage);
    expect(state().creatingImage, isTrue);
    expect(state().awaitingReply, isTrue);
    expect(state().entries.whereType<ReplyEntry>(), isEmpty);

    wire.add(ChatStreamDone(imageExchange('Draw a fox')));
    await sending;
    expect(state().pending, isEmpty);
    final reply = state().messages.last;
    expect(reply.isImage, isTrue);
    expect(reply.imageUrl, imagePath(1));
    expect(reply.content, 'Draw a fox');
  });

  test('a TEXT reply on the same path streams as before', () async {
    await load();
    final sending = vm().send('Hi');
    await flush();
    wire.add(const ChatStreamDelta('Hello'));
    await flush();
    expect(state().pending.single.phase, PendingPhase.streaming);
    wire.add(ChatStreamDone(remote.exchange('Hi')));
    await sending;
    expect(state().messages.last.isImage, isFalse);
  });

  test('a blocked or empty image (AI_PROVIDER_ERROR) says the image failed; '
      'the text stays with Retry (same clientMessageId)', () async {
    await load();
    final sending = vm().send('Draw a fox');
    await flush();
    wire
      ..add(const ChatStreamImagePending())
      ..add(
        const ChatStreamFailed(
          ServerException(
            message: 'The assistant could not answer. Please try again.',
            code: ApiErrorCodes.aiProviderError,
          ),
        ),
      );
    await sending;
    final failed = state().pending.single;
    expect(failed.failure, ApiErrorCodes.imageFailedMessage);
    expect(failed.content, 'Draw a fox');
    expect(failed.failure, isNot(contains('!')));

    final retry = vm().retrySend(failed.localId);
    await flush();
    expect(remote.clientIds.toSet(), hasLength(1));
    wire.add(ChatStreamDone(imageExchange('Draw a fox')));
    await retry;
    expect(state().messages.last.isImage, isTrue);
  });

  test(
    'BUSY during an image keeps the busy text and the server hint',
    () async {
      await load();
      final sending = vm().send('Draw a fox');
      await flush();
      wire
        ..add(const ChatStreamImagePending())
        ..add(
          const ChatStreamFailed(
            ServerException(
              message: 'AI is busy, try again in a moment',
              code: ApiErrorCodes.aiProviderBusy,
              retryAfterSeconds: 9,
            ),
          ),
        );
      await sending;
      expect(
        state().pending.single.failure,
        'AI is busy, try again in a moment',
      );
      expect(state().pending.single.retryAfterSeconds, 9);
    },
  );

  test('IMAGE_GENERATION_DISABLED refreshes the flags and shows the friendly '
      'line', () async {
    await load();
    final sending = vm().send('Draw a fox');
    await flush();
    wire.add(
      ChatStreamFailed(
        ServerException(
          message: ApiErrorCodes.friendlyMessage(
            ApiErrorCodes.imageGenerationDisabled,
          )!,
          code: ApiErrorCodes.imageGenerationDisabled,
        ),
      ),
    );
    await sending;
    final flags =
        container.read(featureFlagsProvider.notifier) as FixedFeatureFlags;
    expect(flags.refreshes, 1);
    expect(
      state().pending.single.failure,
      "Image generation isn't available right now",
    );
  });

  test('leaving during "creating" cancels only the client stream; nothing '
      'is resent', () async {
    await load();
    unawaited(vm().send('Draw a fox'));
    await flush();
    wire.add(const ChatStreamImagePending());
    await flush();
    container.dispose();
    await flush();
    expect(remote.cancelledStreams, 1);
    expect(remote.sent, ['Draw a fox']);
  });
}
