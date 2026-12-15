import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';

/// Spec 012 AC1-6 and AC27 (unit part): the pure timeline.
double _t(int ms) => ms / SplashTimeline.total.inMilliseconds;

void main() {
  test('timeline constants match the spec', () {
    expect(SplashTimeline.total, const Duration(milliseconds: 2400));
    expect(SplashTimeline.barCount, 21);
    expect(SplashTimeline.waveWidth, 143);
    expect(SplashTimeline.dotRadius, 8);
  });

  test('AC1: the same t always gives the same frame', () {
    for (final ms in [0, 250, 720, 1300, 1560, 2100, 2400]) {
      final a = frameAt(_t(ms));
      final b = frameAt(_t(ms));
      expect(a.barHeights, b.barHeights, reason: '$ms');
      expect(
        [a.dotRadius, a.ringRadius, a.ringAlpha, a.strokeAlpha, a.reveal],
        [b.dotRadius, b.ringRadius, b.ringAlpha, b.strokeAlpha, b.reveal],
      );
    }
  });

  test('AC2: t=0 is the dot only, exactly as the native screen', () {
    final f = frameAt(0);
    expect(f.dotRadius, 8);
    expect(f.dotAlpha, 1);
    expect(f.ringAlpha, 0);
    expect(f.hasBars, isFalse);
    expect(f.strokeAlpha, 0);
    expect(f.reveal, 0);
  });

  test('phase 1: the ring expands and fades while the dot pulses', () {
    final f = frameAt(_t(250));
    expect(f.ringRadius, inExclusiveRange(8, 28));
    expect(f.ringAlpha, inExclusiveRange(0, 0.3));
    expect(f.dotRadius, greaterThan(8));
    expect(f.dotRadius, lessThanOrEqualTo(10));
    expect(frameAt(_t(500)).ringAlpha, 0);
    expect(frameAt(_t(500)).dotRadius, closeTo(8, 1e-9));
  });

  test('AC3: at 720 ms, 21 bars in (0, 56] with >= 5 heights, no dot', () {
    final f = frameAt(0.30);
    expect(f.barHeights, hasLength(21));
    for (final h in f.barHeights) {
      expect(h, greaterThan(0));
      expect(h, lessThanOrEqualTo(56));
    }
    expect(f.barHeights.toSet().length, greaterThanOrEqualTo(5));
    expect(f.dotAlpha, 0);
    expect(f.ringAlpha, 0);
    expect(f.reveal, 0);
  });

  test('the waveform speaks: bar heights change between frames', () {
    expect(frameAt(_t(900)).barHeights, isNot(frameAt(_t(1000)).barHeights));
  });

  test('AC4: at 1560 ms bars shrink monotonically; the stroke spans the '
      'wordmark', () {
    final at1300 = frameAt(_t(1300)).barHeights;
    var previous = at1300;
    for (var ms = 1350; ms <= 1600; ms += 50) {
      final heights = frameAt(_t(ms)).barHeights;
      for (var i = 0; i < 21; i++) {
        expect(heights[i], lessThanOrEqualTo(previous[i]), reason: '$ms $i');
      }
      previous = heights;
    }
    final f = frameAt(0.65);
    for (var i = 0; i < 21; i++) {
      expect(f.barHeights[i], inExclusiveRange(0, at1300[i]));
    }
    expect(f.merge, 1);
    expect(f.strokeAlpha, 1);
    final extent = f.strokeExtent(96);
    expect(extent.left, -48);
    expect(extent.right, 48);
    // The bars sit inside the stroke once merged.
    expect(f.barX(0, 96), closeTo(-48 + 1.5, 1e-9));
    expect(f.barX(20, 96), closeTo(48 - 1.5, 1e-9));
  });

  test('AC5: the wordmark is being written at 2100 ms and complete at '
      '2200 ms, when the stroke is gone', () {
    final writing = frameAt(0.875);
    expect(writing.reveal, inExclusiveRange(0, 1));
    expect(SplashTimeline.revealAt(0.875), writing.reveal);
    // The stroke's left end follows the head.
    final extent = writing.strokeExtent(100);
    expect(extent.left, closeTo(-50 + 100 * writing.reveal, 1e-9));
    for (final t in [0.92, 0.95, 1.0]) {
      expect(frameAt(t).reveal, 1);
      expect(frameAt(t).strokeAlpha, 0);
    }
    expect(frameAt(_t(1700)).reveal, inExclusiveRange(0, 1));
  });

  test('AC6: t=1 is the wordmark alone', () {
    final f = frameAt(1);
    expect(f.reveal, 1);
    expect(f.hasBars, isFalse);
    expect(f.ringAlpha, 0);
    expect(f.dotAlpha, 0);
    expect(f.strokeAlpha, 0);
    expect(f.hold, 1);
  });

  test('t outside [0, 1] is clamped', () {
    expect(frameAt(-1).reveal, frameAt(0).reveal);
    expect(frameAt(2).reveal, 1);
  });
}
