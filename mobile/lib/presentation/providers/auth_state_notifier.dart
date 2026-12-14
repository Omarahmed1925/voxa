import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/presentation/providers/tts_preference_view_model.dart';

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

  /// True right after the user deleted their account, so Login confirms it
  /// once ("Your account was deleted").
  final bool accountDeleted;

  const Unauthenticated({
    this.sessionEnded = false,
    this.accountDeleted = false,
  });
}

class AuthStateNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    final subscription = ref.watch(sessionEventsProvider).sessionEnded.listen((
      _,
    ) {
      state = const Unauthenticated(sessionEnded: true);
      unawaited(_forgetImages());
    });
    ref.onDispose(subscription.cancel);
    return const AuthUnknown();
  }

  void setAuthenticated(User user) => state = Authenticated(user);

  void setUnauthenticated() => state = const Unauthenticated();

  /// The server refused an AI request with AI_CONSENT_REQUIRED (for example
  /// the consent text changed): the user is asked again. The router moves an
  /// open chat to the consent screen.
  void aiConsentRequired() {
    if (state case Authenticated(:final user) when user.aiConsent) {
      state = Authenticated(user.copyWith(aiConsent: false));
    }
  }

  /// Login has shown the "session ended" notice; it is shown only once.
  void sessionEndedNoticeShown() {
    if (state case Unauthenticated(sessionEnded: true)) {
      state = const Unauthenticated();
    }
  }

  /// Login has confirmed the deletion; it is shown only once.
  void accountDeletedNoticeShown() {
    if (state case Unauthenticated(accountDeleted: true)) {
      state = const Unauthenticated();
    }
  }

  /// The server deleted the account (its tokens are already cleared by the
  /// repository). Forgets everything else this device kept for it: the image
  /// cache, the read-aloud preference, and in-memory state (every provider
  /// that follows the session rebuilds as signed out). Best effort per store:
  /// one failing never keeps the user signed in.
  Future<void> accountDeleted() async {
    state = const Unauthenticated(accountDeleted: true);
    await _forgetImages();
    if (!ref.mounted) return;
    try {
      await ref.read(ttsPreferenceStoreProvider).clear();
    } on Object {
      // Not secret; left for the next write to replace.
    }
    if (!ref.mounted) return;
    // Usage and flags follow the session and are already signed out.
    ref.invalidate(ttsPreferenceProvider);
  }

  /// Ends the session. The repository clears the stored tokens even when the
  /// server cannot be reached, and the user always ends up logged out.
  Future<void> logout() async {
    try {
      await ref.read(logoutUseCaseProvider).invoke();
    } finally {
      if (ref.mounted) state = const Unauthenticated();
      await _forgetImages();
    }
  }

  /// The image cache is keyed by URL only: emptied when a session ends, so the
  /// next account never sees this one's images. Best effort.
  Future<void> _forgetImages() async {
    if (!ref.mounted) return;
    try {
      await ref.read(clearImageCacheProvider)();
    } on Object {
      // A cache that cannot be emptied now is emptied on the next logout.
    }
  }
}

final authStateProvider = NotifierProvider<AuthStateNotifier, AuthState>(
  AuthStateNotifier.new,
);
