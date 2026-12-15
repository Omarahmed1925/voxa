import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/core/theme/font_licenses.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/repositories/health_repo_impl.dart';
import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/domain/repositories/health_repo.dart';
import 'package:voxa/presentation/screens/splash_screen.dart';
import 'package:voxa/presentation/splash/splash_stage.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';
import 'package:voxa/widgets/state_view.dart';

/// Development entry point for splash screenshots (spec 012 AC30):
/// `flutter run -t lib/dev/main_splash_demo.dart --dart-define=...`
///
/// - `SPLASH_T=<ms>`: the splash frozen at that timeline time (the same
///   `SplashLayout` the screen builds). Each tap moves it on by
///   `SPLASH_STEP` ms (default 200) and wraps after the end, for frame
///   sequences. `SPLASH_FRAMES=250,720,...` instead steps through those
///   times. `SPLASH_ERROR=1` adds the error view under the wordmark.
/// - No `SPLASH_T`: the real app, with the splash slowed by `SPLASH_SCALE`
///   (default 1), and `SPLASH_DEMO`:
///   - `live` (default): the configured backend.
///   - `hold`: the session check never finishes (ready late).
///   - `error`: the check fails after `SPLASH_FAIL_MS` (default 900) as if
///     offline; Retry then uses the configured backend.
///   It prints how many of the first frames missed their budget.
/// - `SPLASH_THEME=light|dark` (frozen frames; the app follows the system).
///
/// The release app (`lib/main.dart`) never imports this file.
void main() {
  if (kReleaseMode) {
    throw StateError('The splash demo is a development tool only.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  ErrorReporting.install();
  if (_frozenMs >= 0) {
    runApp(const _FrozenSplashApp());
    return;
  }
  timeDilation = _scale;
  _reportFrameBudget();
  runApp(
    ProviderScope(
      overrides: [
        if (_mode != 'live')
          healthRepoProvider.overrideWith(
            (ref) => _DemoHealthRepo(
              HealthRepoImpl(
                remoteDataSource: ref.watch(healthRemoteDataSourceProvider),
              ),
            ),
          ),
      ],
      child: const VoxaApp(),
    ),
  );
}

const int _frozenMs = int.fromEnvironment('SPLASH_T', defaultValue: -1);
const int _stepMs = int.fromEnvironment('SPLASH_STEP', defaultValue: 200);
const String _frames = String.fromEnvironment('SPLASH_FRAMES');
const bool _frozenError = int.fromEnvironment('SPLASH_ERROR') == 1;
const String _mode = String.fromEnvironment(
  'SPLASH_DEMO',
  defaultValue: 'live',
);
const String _theme = String.fromEnvironment('SPLASH_THEME');
const int _failMs = int.fromEnvironment('SPLASH_FAIL_MS', defaultValue: 900);
final double _scale = double.parse(
  const String.fromEnvironment('SPLASH_SCALE', defaultValue: '1'),
);

/// Counts the frames of the first splash run (scaled) that took longer
/// than one 60 Hz frame to build or to rasterize. Prints numbers only.
void _reportFrameBudget() {
  const budget = Duration(microseconds: 16667);
  final until = SplashTimeline.total * _scale;
  final timings = <FrameTiming>[];
  final watch = Stopwatch()..start();
  void collect(List<FrameTiming> batch) {
    if (watch.elapsed > until) return;
    timings.addAll(batch);
  }

  SchedulerBinding.instance.addTimingsCallback(collect);
  Timer(until + const Duration(seconds: 1), () {
    SchedulerBinding.instance.removeTimingsCallback(collect);
    final slow = timings.where(
      (t) => t.buildDuration > budget || t.rasterDuration > budget,
    );
    final worstBuild = timings.fold<int>(
      0,
      (m, t) => t.buildDuration.inMicroseconds > m
          ? t.buildDuration.inMicroseconds
          : m,
    );
    final worstRaster = timings.fold<int>(
      0,
      (m, t) => t.rasterDuration.inMicroseconds > m
          ? t.rasterDuration.inMicroseconds
          : m,
    );
    debugPrint(
      'splash demo frames: ${timings.length} total, ${slow.length} over '
      'budget, worst build ${worstBuild}us, worst raster ${worstRaster}us',
    );
  });
}

class _DemoHealthRepo implements HealthRepo {
  _DemoHealthRepo(this._real);

  final HealthRepo _real;
  int _calls = 0;

  @override
  Future<BackendHealth> checkHealth() {
    _calls++;
    if (_mode == 'hold') return Completer<BackendHealth>().future;
    if (_mode == 'error' && _calls == 1) {
      return Future.delayed(
        const Duration(milliseconds: _failMs),
        () => throw const NetworkException(
          message: ErrorInterceptor.networkMessage,
        ),
      );
    }
    return _real.checkHealth();
  }
}

class _FrozenSplashApp extends StatelessWidget {
  const _FrozenSplashApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: switch (_theme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    home: const _FrozenSplash(),
  );
}

class _FrozenSplash extends StatefulWidget {
  const _FrozenSplash();

  @override
  State<_FrozenSplash> createState() => _FrozenSplashState();
}

class _FrozenSplashState extends State<_FrozenSplash> {
  int _ms = _frozenMs;

  static final List<int> _list = [
    for (final part in _frames.split(','))
      if (part.trim().isNotEmpty) int.parse(part.trim()),
  ];

  @override
  void initState() {
    super.initState();
    if (_list.isNotEmpty) _ms = _list.first;
  }

  void _step() {
    final total = SplashTimeline.total.inMilliseconds;
    setState(() {
      if (_list.isNotEmpty) {
        _ms = _list[(_list.indexOf(_ms) + 1) % _list.length];
      } else {
        _ms = _ms + _stepMs > total ? 0 : _ms + _stepMs;
      }
    });
    debugPrint('splash demo: frame at $_ms ms');
  }

  @override
  Widget build(BuildContext context) => SplashLayout(
    progress: AlwaysStoppedAnimation(_ms / SplashTimeline.total.inMilliseconds),
    mode: SplashMode.full,
    onTap: _step,
    error: _frozenError
        ? StateView.error(
            title: SplashScreen.errorTitle,
            message: SplashScreen.networkMessage,
            onAction: () {},
          )
        : null,
  );
}
