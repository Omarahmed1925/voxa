import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';

/// Which version of the splash plays (spec 012 AC15, AC17).
enum SplashMode {
  /// Cold start: the whole timeline (dot, waveform, ink stroke, wordmark).
  full,

  /// The splash again in the same process: the wordmark fades in.
  short,

  /// Reduced motion: the final frame, with no painter at all.
  still,
}

/// The splash stage: the brand animation over the wordmark, centered in a
/// full-width box. [progress] runs 0..1 over the timeline ([SplashMode.full])
/// or over the short fade ([SplashMode.short]); it is ignored when
/// [SplashMode.still].
///
/// One semantics node ("Voxa"), one [RepaintBoundary], one painter that
/// repaints with [progress]. The wordmark is a normal [Text], laid out only
/// when the theme, text scale or width changes, and revealed by a
/// paint-time clip.
class SplashStage extends StatefulWidget {
  const SplashStage({super.key, required this.progress, required this.mode});

  final Animation<double> progress;
  final SplashMode mode;

  @override
  State<SplashStage> createState() => _SplashStageState();
}

class _SplashStageState extends State<SplashStage> {
  /// Filled in by the wordmark's layout, read by the painter.
  final SplashGeometry _geometry = SplashGeometry();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mode = widget.mode;
    final Widget text = Text(
      AppConfig.appName,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
      style: theme.textTheme.displayMedium?.copyWith(color: scheme.onSurface),
    );
    // Large text scales the wordmark down to the width it has; the stroke
    // follows the fitted width.
    final Widget wordmark = SplashWordmarkMeasure(
      geometry: _geometry,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: mode == SplashMode.full
            ? ClipRect(
                clipper: SplashRevealClipper(widget.progress),
                child: text,
              )
            : text,
      ),
    );
    final Widget box = ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: SplashTimeline.stageMinHeight,
      ),
      child: Center(child: wordmark),
    );
    return Semantics(
      label: AppConfig.appName,
      container: true,
      child: ExcludeSemantics(
        child: mode == SplashMode.still
            ? box
            : RepaintBoundary(
                child: CustomPaint(
                  foregroundPainter: SplashPainter(
                    progress: widget.progress,
                    mode: mode,
                    ink: scheme.primary,
                    paper: scheme.surface,
                    geometry: _geometry,
                    curve: AppMotion.of(context).standard,
                  ),
                  willChange: true,
                  child: box,
                ),
              ),
      ),
    );
  }
}

/// The measured (fitted) wordmark size, shared by layout and paint.
class SplashGeometry {
  double wordmarkWidth = 0;
}

/// Records its child's laid-out width in [geometry]; the stroke reads it.
class SplashWordmarkMeasure extends SingleChildRenderObjectWidget {
  const SplashWordmarkMeasure({super.key, required this.geometry, super.child});

  final SplashGeometry geometry;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderSplashWordmarkMeasure(geometry);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSplashWordmarkMeasure renderObject,
  ) => renderObject.geometry = geometry;
}

/// Render object of [SplashWordmarkMeasure].
class RenderSplashWordmarkMeasure extends RenderProxyBox {
  RenderSplashWordmarkMeasure(this._geometry);

  SplashGeometry _geometry;
  set geometry(SplashGeometry value) {
    _geometry = value;
    if (hasSize) value.wordmarkWidth = size.width;
  }

  @override
  void performLayout() {
    super.performLayout();
    _geometry.wordmarkWidth = size.width;
  }
}

/// Reveals the wordmark from the left as the stroke head passes (paint-time
/// only: no layout, no rebuild). Glyph overhang stays visible once written.
class SplashRevealClipper extends CustomClipper<Rect> {
  SplashRevealClipper(this.progress) : super(reclip: progress);

  final Animation<double> progress;

  /// The written fraction of the wordmark, 0..1.
  double get reveal => SplashTimeline.revealAt(progress.value);

  @override
  Rect getClip(Size size) {
    final reveal = this.reveal;
    if (reveal <= 0) return Rect.zero;
    final overhang = size.height;
    final right = reveal >= 1 ? size.width + overhang : size.width * reveal;
    return Rect.fromLTRB(-overhang, -overhang, right, size.height + overhang);
  }

  @override
  bool shouldReclip(SplashRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

/// Paints one splash frame: the dot and its ring, the waveform bars and the
/// ink stroke ([SplashMode.full]), or the paper cover that fades the
/// wordmark in ([SplashMode.short]). Paint objects are reused; each frame
/// is O(bars).
class SplashPainter extends CustomPainter {
  SplashPainter({
    required this.progress,
    required this.mode,
    required this.ink,
    required this.paper,
    required this.geometry,
    required this.curve,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final SplashMode mode;

  /// Dot, ring, bars and stroke (`colorScheme.primary`).
  final Color ink;

  /// The page (`colorScheme.surface`).
  final Color paper;
  final SplashGeometry geometry;

  /// The short version's fade curve (`AppMotion.standard`).
  final Curve curve;

  final Paint _fill = Paint();
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  /// The frame this painter draws now.
  SplashFrame get frame => frameAt(progress.value);

  Color _ink(double alpha) => ink.withValues(alpha: ink.a * alpha);

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == SplashMode.short) {
      final cover = 1 - curve.transform(progress.value);
      if (cover > 0) {
        _fill.color = paper.withValues(alpha: paper.a * cover);
        canvas.drawRect(Offset.zero & size, _fill);
      }
      return;
    }
    if (mode != SplashMode.full) return;

    final frame = this.frame;
    final center = size.center(Offset.zero);
    final wordmarkWidth = geometry.wordmarkWidth;

    if (frame.ringAlpha > 0) {
      _line
        ..strokeWidth = SplashTimeline.ringStroke
        ..color = _ink(frame.ringAlpha);
      canvas.drawCircle(center, frame.ringRadius, _line);
    }
    if (frame.dotAlpha > 0) {
      _fill.color = _ink(frame.dotAlpha);
      canvas.drawCircle(center, frame.dotRadius, _fill);
    }
    if (frame.hasBars) {
      _line
        ..strokeWidth = SplashTimeline.barWidth
        ..color = ink;
      _fill.color = ink;
      for (var i = 0; i < frame.barHeights.length; i++) {
        final x = center.dx + frame.barX(i, wordmarkWidth);
        _capsule(
          canvas,
          Offset(x, center.dy),
          length: frame.barHeights[i],
          width: SplashTimeline.barWidth,
          vertical: true,
        );
      }
    }
    if (frame.strokeAlpha > 0) {
      final extent = frame.strokeExtent(wordmarkWidth);
      _line
        ..strokeWidth = SplashTimeline.strokeWidth
        ..color = _ink(frame.strokeAlpha);
      _fill.color = _ink(frame.strokeAlpha);
      final left = center.dx + extent.left;
      final right = center.dx + extent.right;
      _capsule(
        canvas,
        Offset((left + right) / 2, center.dy),
        length: right - left,
        width: SplashTimeline.strokeWidth,
        vertical: false,
      );
    }
  }

  /// A round-capped line of total [length] (caps included) centered on
  /// [middle]; at or below [width] it is a dot of that diameter.
  void _capsule(
    Canvas canvas,
    Offset middle, {
    required double length,
    required double width,
    required bool vertical,
  }) {
    final half = math.max(0.0, length - width) / 2;
    if (half == 0) {
      canvas.drawCircle(middle, width / 2, _fill);
      return;
    }
    final delta = vertical ? Offset(0, half) : Offset(half, 0);
    canvas.drawLine(middle - delta, middle + delta, _line);
  }

  @override
  bool shouldRepaint(SplashPainter oldDelegate) =>
      oldDelegate.ink != ink ||
      oldDelegate.paper != paper ||
      oldDelegate.mode != mode ||
      oldDelegate.progress != progress;
}
