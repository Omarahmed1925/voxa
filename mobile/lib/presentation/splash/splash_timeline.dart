import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';

/// The splash brand moment, "spoken ink" (spec 012 §2): a dot goes live,
/// opens into a voice waveform, flattens into an ink stroke, and the stroke
/// writes the wordmark.
///
/// Everything here is a pure function of the timeline position `t` in
/// `[0, 1]` (one linear 2400 ms controller). The 2400 ms total and the
/// [write] curve are proposals for DESIGN_SYSTEM.md (Motion), so they live
/// here and not in `AppMotion`. Milliseconds are timeline time.
abstract final class SplashTimeline {
  /// The whole animation, played once per process.
  static const Duration total = Duration(milliseconds: 2400);

  /// The longest the first frame (the still dot) waits for the native
  /// launch screen to go before the animation starts anyway.
  static const Duration launchScreenTimeout = Duration(milliseconds: 1500);

  /// The stroke head writing the wordmark: slow start, long settle.
  static const Curve write = Cubic(0.3, 0, 0.1, 1);

  // Phase 1, dot live.
  static const double dotLiveStartMs = 0;
  static const double dotLiveEndMs = 500;

  // Phase 2, waveform. The dot fades out over its first 150 ms; the bars
  // grow (and spread out from the dot) until [waveGrowEndMs].
  static const double waveStartMs = 400;
  static const double dotFadeEndMs = 550;
  static const double waveGrowEndMs = 850;
  static const double waveEndMs = 1300;

  // Phase 3, ink stroke. The bars flatten onto the stroke, which narrows
  // (or widens) from the waveform's width to the wordmark's width.
  static const double inkStartMs = 1300;
  static const double mergeEndMs = 1550;
  static const double flattenEndMs = 1650;
  static const double inkEndMs = 1800;

  // Phase 4, wordmark. The stroke head sweeps left to right and the text
  // appears behind it; the stroke fades over the last 150 ms.
  static const double writeStartMs = 1650;
  static const double strokeFadeStartMs = 2050;
  static const double writeEndMs = 2200;

  // Phase 5, hold: the wordmark alone, a calm beat.
  static const double holdEndMs = 2400;

  /// The dot, exactly as the native launch screen draws it (16dp).
  static const double dotRadius = 8;

  /// The dot swells by this fraction and back as the mic goes live.
  static const double dotPulse = 0.25;

  /// The faint ring around the dot: radius from [dotRadius] to this, alpha
  /// from [ringAlpha] to 0.
  static const double ringMaxRadius = 28;
  static const double ringAlpha = 0.3;
  static const double ringStroke = 2;

  /// The waveform: 21 round-cap bars, 3dp wide every 7dp (143dp overall).
  static const int barCount = 21;
  static const double barWidth = 3;
  static const double barStride = 7;
  static const double barMaxHeight = 56;

  /// Bars never fall below this share of their amplitude while speaking.
  static const double barRest = 0.45;

  /// Width of the bell envelope, in bars (one standard deviation).
  static const double bellSigma = 6;

  /// Seeded per-bar variation (fixed, so every run looks the same).
  static const int seed = 7;
  static const double amplitudeMin = 0.55;
  static const double frequencyMinHz = 2.5;
  static const double frequencySpreadHz = 1;

  /// The ink stroke under the waveform, then through the wordmark.
  static const double strokeWidth = 3;

  /// The stage is at least this tall, so the ring and the bars (56dp)
  /// always paint inside it.
  static const double stageMinHeight = 64;

  /// Overall width of the waveform, from the outer edge of the first bar
  /// to the outer edge of the last one.
  static const double waveWidth = (barCount - 1) * barStride + barWidth;

  static const double _totalMs = holdEndMs;
  static const int _middleBar = barCount ~/ 2;

  /// Per bar: amplitude (bell envelope times a seeded value), frequency in
  /// Hz of timeline time, and phase in cycles.
  static final List<({double amplitude, double frequency, double phase})>
  _bars = () {
    final random = math.Random(seed);
    return List.generate(barCount, (i) {
      final offset = (i - _middleBar) / bellSigma;
      final bell = math.exp(-offset * offset / 2);
      final seeded = amplitudeMin + (1 - amplitudeMin) * random.nextDouble();
      return (
        amplitude: bell * seeded,
        frequency: frequencyMinHz + frequencySpreadHz * random.nextDouble(),
        phase: random.nextDouble(),
      );
    }, growable: false);
  }();

  /// The reveal fraction of the wordmark at [t] (0 hidden, 1 complete).
  /// Used by the paint-time clip, which needs nothing else.
  static double revealAt(double t) =>
      write.transform(_progress(_ms(t), writeStartMs, writeEndMs));

  static double _ms(double t) => t.clamp(0.0, 1.0) * _totalMs;

  static double _progress(double ms, double start, double end) =>
      ((ms - start) / (end - start)).clamp(0.0, 1.0);

  /// The speaking height of bar [i] at timeline time [ms].
  static double _speakingHeight(int i, double ms) {
    final bar = _bars[i];
    final seconds = ms / Duration.millisecondsPerSecond;
    final wave = math.sin(2 * math.pi * (bar.frequency * seconds + bar.phase));
    return barMaxHeight *
        bar.amplitude *
        (barRest + (1 - barRest) * wave.abs());
  }
}

/// One frame of the splash at timeline position [t]: what to paint, before
/// it is placed (the stroke and the bars need the measured wordmark width).
@immutable
class SplashFrame {
  const SplashFrame._({
    required this.t,
    required this.dotLive,
    required this.wave,
    required this.ink,
    required this.write,
    required this.hold,
    required this.dotRadius,
    required this.dotAlpha,
    required this.ringRadius,
    required this.ringAlpha,
    required this.barHeights,
    required this.barSpread,
    required this.merge,
    required this.strokeAlpha,
    required this.reveal,
  });

  /// Timeline position, 0..1.
  final double t;

  /// Raw progress of each phase, 0..1.
  final double dotLive;
  final double wave;
  final double ink;
  final double write;
  final double hold;

  /// The dot (with its pulse) and its opacity.
  final double dotRadius;
  final double dotAlpha;

  /// The "mic goes live" ring; alpha 0 means it is not painted.
  final double ringRadius;
  final double ringAlpha;

  /// Visible height of each bar, empty when no bar is painted.
  final List<double> barHeights;

  /// How far the bars have spread out from the dot, 0..1.
  final double barSpread;

  /// How far the waveform has merged into the stroke (0: waveform width,
  /// 1: wordmark width).
  final double merge;

  /// Opacity of the ink stroke; 0 means it is not painted.
  final double strokeAlpha;

  /// How much of the wordmark is written, 0..1 (a clip, not a width).
  final double reveal;

  bool get hasBars => barHeights.isNotEmpty;

  /// Horizontal offset of bar [i]'s center from the stage center.
  double barX(int i, double wordmarkWidth) {
    const span = SplashTimeline.waveWidth - SplashTimeline.barWidth;
    final target = math.max(0.0, wordmarkWidth - SplashTimeline.barWidth);
    final width = span + (target - span) * merge;
    return (i / (SplashTimeline.barCount - 1) - 0.5) * width * barSpread;
  }

  /// The stroke's left and right edges (caps included), as offsets from the
  /// stage center. Its full width is the wordmark's once merged; while the
  /// word is written, its left end follows the stroke head.
  ({double left, double right}) strokeExtent(double wordmarkWidth) {
    const from = SplashTimeline.waveWidth / 2;
    final half = from + (wordmarkWidth / 2 - from) * merge;
    return (left: -half + 2 * half * reveal, right: half);
  }
}

/// The splash at timeline position [t] in `[0, 1]`. Pure: the same [t]
/// always gives the same frame.
SplashFrame frameAt(double t) {
  const motion = AppMotion.tokens;
  final ms = SplashTimeline._ms(t);
  double progress(double start, double end) =>
      SplashTimeline._progress(ms, start, end);

  // 1. Dot live.
  final dotLive = progress(
    SplashTimeline.dotLiveStartMs,
    SplashTimeline.dotLiveEndMs,
  );
  final live = motion.standard.transform(dotLive);
  final pulse = 1 + SplashTimeline.dotPulse * math.sin(math.pi * live);
  final dotAlpha =
      1 - progress(SplashTimeline.waveStartMs, SplashTimeline.dotFadeEndMs);
  // At 0 the ring is exactly under the dot, and at 1 it is gone.
  final ringAlpha = dotLive == 0 ? 0.0 : SplashTimeline.ringAlpha * (1 - live);

  // 2. Waveform.
  final wave = progress(SplashTimeline.waveStartMs, SplashTimeline.waveEndMs);
  final grow = motion.enter.transform(
    progress(SplashTimeline.waveStartMs, SplashTimeline.waveGrowEndMs),
  );

  // 3. Ink stroke. The bars stop speaking at its start, so they only shrink.
  final ink = progress(SplashTimeline.inkStartMs, SplashTimeline.inkEndMs);
  final flatten = motion.exit.transform(
    progress(SplashTimeline.inkStartMs, SplashTimeline.flattenEndMs),
  );
  final merge = motion.standard.transform(
    progress(SplashTimeline.inkStartMs, SplashTimeline.mergeEndMs),
  );
  final barsShown = grow > 0 && flatten < 1;
  final speakingMs = math.min(ms, SplashTimeline.waveEndMs);
  final barHeights = barsShown
      ? List<double>.unmodifiable([
          for (var i = 0; i < SplashTimeline.barCount; i++)
            SplashTimeline._speakingHeight(i, speakingMs) *
                grow *
                (1 - flatten),
        ])
      : const <double>[];

  // 4. Wordmark.
  final write = progress(
    SplashTimeline.writeStartMs,
    SplashTimeline.writeEndMs,
  );
  final fade = motion.standard.transform(
    progress(SplashTimeline.strokeFadeStartMs, SplashTimeline.writeEndMs),
  );
  final strokeAlpha = merge * (1 - fade);

  return SplashFrame._(
    t: t,
    dotLive: dotLive,
    wave: wave,
    ink: ink,
    write: write,
    hold: progress(SplashTimeline.writeEndMs, SplashTimeline.holdEndMs),
    dotRadius: SplashTimeline.dotRadius * pulse,
    dotAlpha: dotAlpha,
    ringRadius:
        SplashTimeline.dotRadius +
        (SplashTimeline.ringMaxRadius - SplashTimeline.dotRadius) * live,
    ringAlpha: ringAlpha,
    barHeights: barHeights,
    barSpread: grow,
    merge: merge,
    strokeAlpha: strokeAlpha,
    reveal: SplashTimeline.revealAt(t),
  );
}
