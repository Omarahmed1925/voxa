import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/user.dart';

/// App-wide session state. The router's redirect guard follows it.
sealed class AuthState {
  const AuthState();
}

/// Start-up: the splash has not decided yet.
class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class Authenticated extends AuthState {
  final User user;

  const Authenticated(this.user);
}

class Unauthenticated extends AuthState {
  /// True when the session ended on its own (refresh rejected, token revoked),
  /// so Login explains why the user is there.
  final bool sessionEnded;

  const Unauthenticated({this.sessionEnded = false});
}

class AuthStateNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    final subscription = ref
        .watch(sessionEventsProvider)
        .sessionEnded
        .listen((_) => state = const Unauthenticated(sessionEnded: true));
    ref.onDispose(subscription.cancel);
    return const AuthUnknown();
  }

  void setAuthenticated(User user) => state = Authenticated(user);

  void setUnauthenticated() => state = const Unauthenticated();

  /// Login has shown the "session ended" notice; it is shown only once.
  void sessionEndedNoticeShown() {
    if (state case Unauthenticated(sessionEnded: true)) {
      state = const Unauthenticated();
    }
  }

  /// Ends the session. The repository clears the stored tokens even when the
  /// server cannot be reached, and the user always ends up logged out.
  Future<void> logout() async {
    try {
      await ref.read(logoutUseCaseProvider).invoke();
    } finally {
      if (ref.mounted) state = const Unauthenticated();
    }
  }
}

final authStateProvider = NotifierProvider<AuthStateNotifier, AuthState>(
  AuthStateNotifier.new,
);
