import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';
import 'package:voxa/domain/use_cases/logout_use_case.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

import '../../helpers/fakes.dart';
import '../../helpers/voice_fakes.dart';

/// Spec 009 AC21: the session provider (app-wide auth state).
class _AuthRepo implements AuthRepo {
  bool failLogout = false;
  int logouts = 0;

  @override
  Future<void> logout() async {
    logouts++;
    if (failLogout) throw StateError('offline');
  }

  @override
  Future<User> register(RegisterRequest request) => throw UnimplementedError();

  @override
  Future<User> login(LoginRequest request) => throw UnimplementedError();

  @override
  Future<User> getCurrentUser() => throw UnimplementedError();

  @override
  Future<bool> hasStoredSession() async => false;

  @override
  Future<void> deleteAccount(String password) => throw UnimplementedError();
}

void main() {
  late SessionEvents events;
  late _AuthRepo repo;
  late InMemoryTtsPreferenceStore tts;
  late int imageCacheClears;
  late ProviderContainer container;

  setUp(() {
    events = SessionEvents();
    repo = _AuthRepo();
    tts = InMemoryTtsPreferenceStore(false);
    imageCacheClears = 0;
    container = ProviderContainer(
      overrides: [
        sessionEventsProvider.overrideWithValue(events),
        logoutUseCaseProvider.overrideWithValue(LogoutUseCase(authRepo: repo)),
        ttsPreferenceStoreProvider.overrideWithValue(tts),
        clearImageCacheProvider.overrideWithValue(() async {
          imageCacheClears++;
        }),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(events.dispose);
  });

  AuthState state() => container.read(authStateProvider);
  AuthStateNotifier notifier() => container.read(authStateProvider.notifier);

  test('starts unknown; sign-in and sign-out set the state', () {
    expect(state(), isA<AuthUnknown>());
    notifier().setAuthenticated(testUser);
    expect(state(), isA<Authenticated>());
    notifier().setUnauthenticated();
    expect(state(), isA<Unauthenticated>());
  });

  test('a "session ended" event from the data layer signs out with the '
      'notice once, and empties the image cache', () async {
    notifier().setAuthenticated(testUser);
    events.emitSessionEnded();
    await Future<void>.delayed(Duration.zero);

    expect(state(), isA<Unauthenticated>());
    expect((state() as Unauthenticated).sessionEnded, isTrue);
    expect(imageCacheClears, 1);
    notifier().sessionEndedNoticeShown();
    expect((state() as Unauthenticated).sessionEnded, isFalse);
  });

  test(
    'logout always ends signed out, even when the server is unreachable',
    () async {
      notifier().setAuthenticated(testUser);
      repo.failLogout = true;
      await expectLater(notifier().logout(), throwsStateError);
      expect(state(), isA<Unauthenticated>());
      expect(repo.logouts, 1);
      expect(imageCacheClears, 1);
    },
  );

  test('account deleted: the notice once, the read-aloud preference and the '
      'image cache are forgotten', () async {
    notifier().setAuthenticated(testUser);
    await notifier().accountDeleted();

    expect((state() as Unauthenticated).accountDeleted, isTrue);
    expect(tts.clears, 1);
    expect(imageCacheClears, 1);
    notifier().accountDeletedNoticeShown();
    expect((state() as Unauthenticated).accountDeleted, isFalse);
  });
}
