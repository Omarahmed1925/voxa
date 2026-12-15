import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

import 'chat_fakes.dart';
import 'voice_fakes.dart';

/// Today's counts, changeable by the test; counts every refresh.
class TestUsage extends UsageViewModel {
  TestUsage(this.initial);

  final Usage initial;
  int refreshes = 0;

  @override
  Future<Usage> build() async => initial;

  @override
  Future<void> refresh() async {
    refreshes++;
  }

  void set(Usage usage) => state = AsyncData(usage);
}

/// `used` of `limit` chat replies today, resetting at [resetsAt].
Usage chatUsage(int used, int limit, {DateTime? resetsAt}) => Usage(
  imageGenerationEnabled: false,
  resetsAt: resetsAt ?? DateTime.utc(2026, 12, 8),
  chat: UsageCount(used: used, limit: limit),
);

/// Streamed replies the test drives: each send opens one controller in
/// [turns]; the test adds deltas, then done or failed.
class ManualStreams {
  ManualStreams(this.remote) {
    remote.onStream = (content, clientMessageId) {
      final controller = StreamController<ChatStreamEvent>();
      turns.add(controller);
      contents.add(content);
      return controller.stream;
    };
  }

  final FakeChatRemoteDataSource remote;
  final List<StreamController<ChatStreamEvent>> turns = [];
  final List<String> contents = [];

  StreamController<ChatStreamEvent> get last => turns.last;

  void delta(String text) => last.add(ChatStreamDelta(text));

  /// Ends the last turn with the stored exchange ([reply] as the answer).
  void done({String? reply, int? index}) {
    final i = index ?? turns.length - 1;
    turns[i].add(ChatStreamDone(remote.exchange(contents[i], reply: reply)));
    unawaited(turns[i].close());
  }

  void fail(AppException error, {int? index}) {
    final i = index ?? turns.length - 1;
    turns[i].add(ChatStreamFailed(error));
    unawaited(turns[i].close());
  }
}

/// A recognizer that answers at once with [words] (or nothing).
class InstantSpeechInput extends FakeSpeechInput {
  InstantSpeechInput(this.words);

  final String words;

  @override
  Stream<SpeechEvent> listen({String? localeId}) {
    final stream = super.listen(localeId: localeId);
    scheduleMicrotask(() {
      finalResult(words);
      end();
    });
    return stream;
  }
}

/// A speech engine that finishes every sentence at once.
class InstantSpeechOutput extends FakeSpeechOutput {
  @override
  Future<void> speak(String text) {
    spoken.add(text);
    return Future.value();
  }
}

/// The Talk edges, faked: chat API, voice, usage.
class TalkFakes {
  /// [manualStreams]: the test drives each reply through [streams];
  /// otherwise a reply arrives at once ("Reply to ...").
  TalkFakes({
    FakeSpeechInput? input,
    FakeSpeechOutput? output,
    Usage? usage,
    bool manualStreams = true,
  }) : voice = VoiceFakes(input: input, output: output),
       usage = TestUsage(usage ?? chatUsage(0, 50)) {
    if (manualStreams) streams = ManualStreams(remote);
  }

  final FakeChatRemoteDataSource remote = FakeChatRemoteDataSource();
  late final ManualStreams streams;
  final VoiceFakes voice;
  final TestUsage usage;

  FakeSpeechInput get input => voice.input;
  FakeSpeechOutput get output => voice.output;

  List<Override> get overrides => [
    chatRemoteDataSourceProvider.overrideWithValue(remote),
    ...voice.overrides,
    usageProvider.overrideWith(() => usage),
  ];
}
