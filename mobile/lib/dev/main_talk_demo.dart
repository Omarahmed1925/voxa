import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/theme/font_licenses.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source_impl.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

/// Development entry point for Talk mode screenshots (spec 011), where the
/// emulator's microphone and speech engine are not usable:
/// `flutter run -t lib/dev/main_talk_demo.dart --dart-define=TALK_DEMO=...`
///
/// The real app against the configured backend, with a scripted recognizer
/// (it "hears" a question word by word) and a silent speech engine that
/// takes about as long as reading each sentence. `TALK_DEMO` holds one
/// state for a screenshot:
/// - `loop` (default): the whole loop, turn after turn.
/// - `listening`: the words keep coming; no final result.
/// - `thinking`: the reply is held back for a minute.
/// - `speaking`: each sentence "plays" for a minute.
/// - `finishing`: as `thinking`; tap to ask again and the next question
///   waits for the held reply.
/// - `error`: every send fails as if offline.
/// - `lowquota` / `limit`: today's counts show 3 / 0 replies left.
/// - `unavailable`: no recognizer. `nospeech`: no speech engine.
/// - `permission`: not granted yet (rationale). `blocked`: off in Settings.
///
/// The release app (`lib/main.dart`) never imports this file.
void main() {
  if (kReleaseMode) {
    throw StateError('The Talk demo is a development tool only.');
  }
  registerFontLicenses();
  ErrorReporting.install();
  runApp(
    ProviderScope(
      overrides: [
        speechInputProvider.overrideWithValue(_ScriptedSpeechInput()),
        speechOutputProvider.overrideWithValue(_PacedSpeechOutput()),
        chatRemoteDataSourceProvider.overrideWith(
          (ref) => _DemoChat(
            ChatRemoteDataSourceImpl(
              webServices: ref.watch(webServicesProvider),
            ),
          ),
        ),
        if (_mode == 'lowquota' || _mode == 'limit')
          usageProvider.overrideWith(_DemoUsage.new),
      ],
      child: const VoxaApp(),
    ),
  );
}

const String _mode = String.fromEnvironment('TALK_DEMO', defaultValue: 'loop');

const List<String> _questions = [
  'What is a good way to start a slow Sunday morning',
  'And what could I cook for lunch with tomatoes and bread',
  'Thanks, keep it short please',
];

class _ScriptedSpeechInput implements SpeechInput {
  StreamController<SpeechEvent>? _session;
  Timer? _timer;
  int _turn = 0;
  String _heard = '';

  @override
  Future<SpeechPermission> permission() async => switch (_mode) {
    'permission' => SpeechPermission.denied,
    'blocked' => SpeechPermission.permanentlyDenied,
    _ => SpeechPermission.granted,
  };

  @override
  Future<SpeechAvailability> initialize() async {
    // Long enough to see "Getting ready".
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return switch (_mode) {
      'unavailable' => SpeechAvailability.unavailable,
      'blocked' => SpeechAvailability.permissionPermanentlyDenied,
      _ => SpeechAvailability.available,
    };
  }

  @override
  Stream<SpeechEvent> listen({String? localeId}) {
    _close();
    final session = StreamController<SpeechEvent>();
    _session = session;
    final words = _questions[_turn++ % _questions.length].split(' ');
    var index = 0;
    _heard = '';
    _timer = Timer(const Duration(milliseconds: 1500), () {
      _timer = Timer.periodic(const Duration(milliseconds: 320), (timer) {
        if (index < words.length) {
          _heard = words.take(++index).join(' ');
          session.add(SpeechPartial(_heard));
          return;
        }
        timer.cancel();
        if (_mode == 'listening') return;
        session
          ..add(const SpeechStopped())
          ..add(SpeechFinal(_heard))
          ..add(const SpeechEnded());
        unawaited(session.close());
      });
    });
    return session.stream;
  }

  @override
  Future<void> stop() async {
    final session = _session;
    if (session == null || session.isClosed) return;
    session
      ..add(SpeechFinal(_heard))
      ..add(const SpeechEnded());
    _close();
  }

  @override
  Future<void> cancel() async => _close();

  void _close() {
    _timer?.cancel();
    final session = _session;
    _session = null;
    if (session != null && !session.isClosed) unawaited(session.close());
  }
}

/// "Speaks" for about as long as reading the sentence takes (a minute each
/// in the `speaking` demo); silent.
class _PacedSpeechOutput implements SpeechOutput {
  Completer<void>? _current;
  Timer? _timer;

  @override
  Future<bool> get isAvailable async => _mode != 'nospeech';

  @override
  Future<void> speak(String text) {
    final current = Completer<void>();
    _current = current;
    _timer?.cancel();
    _timer = Timer(
      _mode == 'speaking'
          ? const Duration(minutes: 1)
          : Duration(milliseconds: 60 * text.length),
      () {
        if (!current.isCompleted) current.complete();
      },
    );
    return current.future;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    final current = _current;
    if (current != null && !current.isCompleted) current.complete();
  }
}

/// The real chat API, with the demo's hold on the stream.
class _DemoChat implements ChatRemoteDataSource {
  _DemoChat(this._real);

  final ChatRemoteDataSource _real;

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  }) => _real.messages(conversationId, before: before, size: size);

  @override
  Future<ChatExchange> send(String conversationId, String content) =>
      _real.send(conversationId, content);

  @override
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  }) {
    Stream<ChatStreamEvent> real() =>
        _real.stream(conversationId, content, clientMessageId: clientMessageId);
    return switch (_mode) {
      'error' => Stream.value(
        const ChatStreamFailed(
          NetworkException(message: ErrorInterceptor.networkMessage),
        ),
      ),
      'thinking' || 'finishing' => Stream.fromFuture(
        Future<void>.delayed(const Duration(minutes: 1)),
      ).asyncExpand((_) => real()),
      _ => real(),
    };
  }
}

/// Today's counts with 3 (or no) replies left.
class _DemoUsage extends UsageViewModel {
  @override
  Future<Usage> build() async => _adjust(await super.build());

  @override
  Future<void> refresh() async {
    final next = await AsyncValue.guard(
      () => ref.read(getUsageUseCaseProvider).invoke(),
    );
    if (ref.mounted) state = next.whenData(_adjust);
  }

  static Usage _adjust(Usage usage) {
    final chat = usage.chat;
    if (chat == null) return usage;
    final left = _mode == 'limit' ? 0 : 3;
    return Usage(
      imageGenerationEnabled: usage.imageGenerationEnabled,
      resetsAt: usage.resetsAt,
      chat: UsageCount(used: chat.limit - left, limit: chat.limit),
      image: usage.image,
    );
  }
}
