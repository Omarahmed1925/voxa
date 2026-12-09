import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

import '../../helpers/chat_fakes.dart';
import '../../helpers/fakes.dart';
import '../../helpers/image_fakes.dart';

/// Spec 008 AC14: one `/me/usage` source for counts and flags, read again
/// after every counted action, and the limit errors on a turn.
void main() {
  late FakeImageRemoteDataSource usageRemote;
  late FakeChatRemoteDataSource chatRemote;
  late ProviderContainer container;
  late StreamController<ChatStreamEvent> wire;
  final chat = chatViewModelProvider('c1');

  void make() {
    usageRemote = FakeImageRemoteDataSource();
    chatRemote = FakeChatRemoteDataSource();
    container = ProviderContainer(
      overrides: [
        ...usageRemote.overrides,
        chatRemoteDataSourceProvider.overrideWithValue(chatRemote),
        clockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 7, 21)),
      ],
    );
    addTearDown(container.dispose);
    chatRemote.onStream = (_, _) {
      wire = StreamController<ChatStreamEvent>();
      return wire.stream;
    };
  }

  void signIn() =>
      container.read(authStateProvider.notifier).setAuthenticated(testUser);

  Future<void> flush() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('signed out: no counts and images off, without a request', () async {
    make();
    expect(await container.read(usageProvider.future), Usage.none);
    expect(await container.read(featureFlagsProvider.future), FeatureFlags.off);
    expect(usageRemote.flagCalls, 0);
  });

  test('one request serves both the counts and the flags', () async {
    make();
    usageRemote.chat = const UsageCount(used: 12, limit: 30);
    signIn();
    final flags = await container.read(featureFlagsProvider.future);
    final usage = await container.read(usageProvider.future);
    expect(flags.imageGenerationEnabled, isTrue);
    expect(usage.chat, const UsageCount(used: 12, limit: 30));
    expect(usageRemote.flagCalls, 1);
  });

  test('a refresh keeps the counts and does not flicker the image '
      'flag', () async {
    make();
    signIn();
    container.listen(imageGenerationEnabledProvider, (_, _) {});
    await container.read(featureFlagsProvider.future);
    final gate = Completer<FeatureFlags>();
    usageRemote.onFlags = () => gate.future;
    final seen = <bool>[];
    container.listen(
      imageGenerationEnabledProvider,
      (_, next) => seen.add(next),
    );

    final refreshing = container.read(usageProvider.notifier).refresh();
    await flush();
    expect(container.read(usageProvider).isLoading, isTrue);
    expect(container.read(usageProvider).value?.chat, isNotNull);
    expect(container.read(imageGenerationEnabledProvider), isTrue);

    gate.complete(const FeatureFlags(imageGenerationEnabled: true));
    await refreshing;
    expect(seen, everyElement(isTrue));
  });

  test('a failed re-read keeps the last flags; a failed first read is '
      'off', () async {
    make();
    usageRemote.onFlags = () async => throw networkError;
    signIn();
    container.listen(imageGenerationEnabledProvider, (_, _) {});
    await expectLater(
      container.read(featureFlagsProvider.future),
      throwsA(isA<NetworkException>()),
    );
    expect(container.read(imageGenerationEnabledProvider), isFalse);

    usageRemote.onFlags = null;
    await container.read(featureFlagsProvider.notifier).ensureLoaded();
    expect(container.read(imageGenerationEnabledProvider), isTrue);

    usageRemote.onFlags = () async => throw networkError;
    await container.read(usageProvider.notifier).refresh();
    expect(container.read(usageProvider).hasError, isTrue);
    expect(container.read(imageGenerationEnabledProvider), isTrue);
  });

  group('after a turn (counted action)', () {
    Future<void> openChat() async {
      make();
      signIn();
      container.listen(chat, (_, _) {});
      container.listen(usageProvider, (_, _) {});
      await container.read(chat.future);
      await container.read(usageProvider.future);
    }

    test('done, also a replay: usage is read again', () async {
      await openChat();
      final before = usageRemote.flagCalls;
      final sending = container.read(chat.notifier).send('Hi');
      await flush();
      usageRemote.chat = const UsageCount(used: 1, limit: 30);
      wire.add(ChatStreamDone(chatRemote.exchange('Hi')));
      await sending;
      await flush();
      expect(usageRemote.flagCalls, before + 1);
      expect(
        container.read(usageProvider).value?.chat,
        const UsageCount(used: 1, limit: 30),
      );
    });

    test('daily limit: a calm limited turn with the reset time and kind, '
        'usage read again', () async {
      await openChat();
      final before = usageRemote.flagCalls;
      final sending = container.read(chat.notifier).send('Draw a fox');
      await flush();
      wire.add(
        ChatStreamFailed(
          ServerException(
            message: ApiErrorCodes.dailyLimitMessage,
            statusCode: 429,
            code: ApiErrorCodes.dailyLimitReached,
            retryAfterSeconds: 10800,
            resetsAt: DateTime.utc(2026, 12, 8),
            limitKind: ApiErrorCodes.limitImage,
          ),
        ),
      );
      await sending;
      await flush();
      final pending = container.read(chat).requireValue.pending.single;
      expect(pending.limitReached, isTrue);
      expect(pending.limitResetsAt, DateTime.utc(2026, 12, 8));
      expect(pending.imageLimit, isTrue);
      expect(pending.content, 'Draw a fox'); // the text is kept
      expect(pending.retryAfterSeconds, isNull);
      expect(usageRemote.flagCalls, before + 1);
    });

    test('daily limit without resetsAt: reset from Retry-After', () async {
      await openChat();
      final sending = container.read(chat.notifier).send('Hi');
      await flush();
      wire.add(
        const ChatStreamFailed(
          ServerException(
            message: ApiErrorCodes.dailyLimitMessage,
            statusCode: 429,
            code: ApiErrorCodes.dailyLimitReached,
            retryAfterSeconds: 3600,
          ),
        ),
      );
      await sending;
      final pending = container.read(chat).requireValue.pending.single;
      expect(pending.limitResetsAt, DateTime.utc(2026, 12, 7, 22));
      expect(pending.imageLimit, isFalse);
    });

    test('one reply at a time: the friendly text and a short wait', () async {
      await openChat();
      final sending = container.read(chat.notifier).send('Hi');
      await flush();
      wire.add(
        const ChatStreamFailed(
          ServerException(
            message: ApiErrorCodes.tooManyStreamsMessage,
            statusCode: 429,
            code: ApiErrorCodes.tooManyStreams,
            retryAfterSeconds: 3,
          ),
        ),
      );
      await sending;
      final pending = container.read(chat).requireValue.pending.single;
      expect(pending.failure, 'One reply at a time. Try again in a moment.');
      expect(pending.retryAfterSeconds, 3);
      expect(pending.limitReached, isFalse);
    });
  });
}
