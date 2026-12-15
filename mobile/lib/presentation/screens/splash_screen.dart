import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/providers/splash_gate.dart';
import 'package:voxa/presentation/providers/splash_view_model.dart';
import 'package:voxa/presentation/splash/launch_screen_gate.dart';
import 'package:voxa/presentation/splash/splash_stage.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';
import 'package:voxa/widgets/state_view.dart';

/// Start screen (spec 012): the "spoken ink" brand animation plays once
/// while the session check runs in parallel. The router moves on at
/// max(animation end, session ready); until the check is done the finished
/// wordmark holds, with no spinner. If the check fails, the animation
/// fast-forwards and the error view (Retry, no auto-retry) shows under the
/// wordmark. A tap skips to the end of the animation, never further.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Title of the error view, for any failure (network, server, unexpected).
  static const String errorTitle = "Couldn't connect to ${AppConfig.appName}";

  /// Body under [errorTitle] when the server can't be reached; it does not
  /// repeat the title.
  static const String networkMessage = 'Check your connection and try again.';

  /// Only [AppException] messages are written for users; anything else gets a generic text.
  static String userMessage(Object error) => switch (error) {
    NetworkException() => networkMessage,
    AppException(:final message) => message,
    _ => ApiErrorCodes.genericMessage,
  };

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SplashTimeline.total,
  );

  /// Decided once, on the first frame.
  SplashMode? _mode;

  /// The animation is over (played, skipped, fast-forwarded or reduced).
  bool _finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (_mode == null) {
      _start(reduced: reduced);
    } else if (reduced && !_finished) {
      // Motion was turned off mid-animation: jump to the end.
      _afterFrame(_skip);
    }
  }

  void _start({required bool reduced}) {
    if (reduced) {
      // The first frame is the final frame; hand off as soon as ready.
      _mode = SplashMode.still;
      _controller.value = 1;
      _finished = true;
      _afterFrame(() => ref.read(splashReleasedProvider.notifier).set());
    } else if (ref.read(splashPlayedProvider)) {
      _mode = SplashMode.short;
      _controller.duration = AppMotion.of(context).long;
      _play();
    } else {
      _mode = SplashMode.full;
      _afterFrame(() => ref.read(splashPlayedProvider.notifier).set());
      // The first frame is the still dot. It starts moving once the native
      // launch screen over it is gone, so the whole animation is seen.
      final gone = ref.read(launchScreenGoneProvider)();
      if (gone == null) {
        _play();
      } else {
        _waiting = true;
        gone.then((_) {
          if (!mounted || !_waiting) return;
          _waiting = false;
          _play();
        });
      }
    }
    _controller.addStatusListener(_onStatus);
    // A check that already failed (the splash built again) fast-forwards too.
    if (_failed(ref.read(splashViewModelProvider))) _afterFrame(_fastForward);
  }

  /// Waiting for the native launch screen to go (the still dot shows).
  bool _waiting = false;

  /// The check failed while waiting: play quickly once visible.
  bool _hurry = false;

  void _play() {
    if (_hurry) {
      _controller.animateTo(1, duration: AppMotion.of(context).short);
    } else {
      _controller.forward();
    }
  }

  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  void _onStatus(AnimationStatus status) {
    if (!status.isCompleted || _finished) return;
    setState(() => _finished = true);
    ref.read(splashReleasedProvider.notifier).set();
  }

  /// Tap: jump to the end; the router decides what happens next.
  void _skip() {
    if (_finished) return;
    _waiting = false;
    _controller.value = 1;
  }

  /// The check failed: play the rest quickly instead of waiting.
  void _fastForward() {
    if (_finished) return;
    if (AppMotion.reduced(context)) {
      _skip();
    } else if (_waiting) {
      _hurry = true;
    } else {
      _controller.animateTo(1, duration: AppMotion.of(context).short);
    }
  }

  static bool _failed(AsyncValue<void> state) =>
      state.hasError && !state.isLoading;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<void>>(splashViewModelProvider, (_, next) {
      if (_failed(next)) _fastForward();
    });
    final startState = ref.watch(splashViewModelProvider);
    final error = startState.error;
    return SplashLayout(
      progress: _controller,
      mode: _mode!,
      onTap: _skip,
      error: _finished && _failed(startState) && error != null
          ? StateView.error(
              title: SplashScreen.errorTitle,
              message: SplashScreen.userMessage(error),
              onAction: () =>
                  ref.read(splashViewModelProvider.notifier).retry(),
            )
          : null,
    );
  }
}

/// The splash page: the stage centered on the window (not inside the safe
/// area, so its dot sits where the native launch dot was), and the [error]
/// view under it. When [error] appears the stage slides up to make room;
/// when it goes, the stage returns to the center. Scrolls at large text.
class SplashLayout extends StatelessWidget {
  const SplashLayout({
    super.key,
    required this.progress,
    required this.mode,
    this.error,
    this.onTap,
  });

  final Animation<double> progress;
  final SplashMode mode;
  final Widget? error;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.of(context);
    final insets = MediaQuery.paddingOf(context);
    // Symmetric insets keep the stage on the window's center.
    final vertical = math.max(insets.top, insets.bottom);
    final horizontal = AppSpacing.screen + math.max(insets.left, insets.right);
    final error = this.error;
    final Widget below = error == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.section),
            child: error,
          );
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontal,
              vertical: vertical,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 2 * vertical),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SplashStage(progress: progress, mode: mode),
                  // Reduced motion: no size animation at all (an
                  // AnimatedSize with a zero duration re-lays itself out).
                  if (AppMotion.reduced(context))
                    below
                  else
                    AnimatedSize(
                      duration: motion.medium,
                      curve: motion.standard,
                      alignment: Alignment.topCenter,
                      child: below,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
