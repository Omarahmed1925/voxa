import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A flag that only ever goes from false to true.
class SplashFlag extends Notifier<bool> {
  @override
  bool build() => false;

  void set() {
    if (!state) state = true;
  }
}

/// Spec 012 AC10-11: the splash animation has finished (or was skipped, or
/// motion is reduced). Until then the router keeps a known auth state on the
/// splash, so navigation happens at max(animation end, session ready).
final splashReleasedProvider = NotifierProvider<SplashFlag, bool>(
  SplashFlag.new,
);

/// Spec 012 AC15: the full splash has started once in this process (this
/// `ProviderScope`); a splash built again plays the short version.
final splashPlayedProvider = NotifierProvider<SplashFlag, bool>(SplashFlag.new);
