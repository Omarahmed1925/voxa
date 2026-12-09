import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/delete_account_view_model.dart';

import '../../helpers/fakes.dart';
import '../../helpers/image_fakes.dart';
import '../../helpers/voice_fakes.dart';

/// Spec 008 AC26: deletion clears every store on success and keeps the
/// session on any failure.
void main() {
  late FakeAuthRemoteDataSource remote;
  late InMemoryTokenStorage storage;
  late FakeImages images;
  late VoiceFakes voice;
  late ProviderContainer container;

  setUp(() {
    remote = FakeAuthRemoteDataSource();
    storage = InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1');
    images = FakeImages();
    voice = VoiceFakes();
    voice.preference.value = false;
    container = ProviderContainer(
      overrides: [
        authRemoteDataSourceProvider.overrideWithValue(remote),
        tokenStorageProvider.overrideWithValue(storage),
        ...images.overrides,
        ...voice.overrides,
        ...FakeImageRemoteDataSource().overrides,
      ],
    );
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).setAuthenticated(testUser);
    container.listen(deleteAccountViewModelProvider, (_, _) {});
  });

  DeleteAccountViewModel vm() =>
      container.read(deleteAccountViewModelProvider.notifier);

  test('success: tokens, image cache and the read-aloud setting are cleared; '
      'signed out with a one-time notice', () async {
    expect(await vm().submit('pw-123456'), isTrue);
    expect(remote.deleteAccountCalls, ['pw-123456']);
    expect(storage.accessToken, isNull);
    expect(storage.refreshToken, isNull);
    expect(images.cacheClears, 1);
    expect(voice.preference.clears, 1);
    expect(voice.preference.value, isNull);
    expect(
      container.read(authStateProvider),
      isA<Unauthenticated>().having((s) => s.accountDeleted, 'notice', isTrue),
    );
  });

  for (final (name, error) in <(String, AppException)>[
    (
      'wrong password',
      const ServerException(
        message: 'The password is incorrect.',
        statusCode: 403,
        code: ApiErrorCodes.passwordIncorrect,
      ),
    ),
    (
      'throttled',
      const ServerException(
        message: ApiErrorCodes.rateLimitedMessage,
        statusCode: 429,
        code: ApiErrorCodes.rateLimited,
        retryAfterSeconds: 900,
      ),
    ),
    ('network failure', networkError),
  ]) {
    test('$name: the error is shown and the session is kept', () async {
      remote.onDeleteAccount = (_) async => throw error;
      expect(await vm().submit('pw-123456'), isFalse);
      expect(container.read(deleteAccountViewModelProvider).error, error);
      expect(storage.refreshToken, 'R1');
      expect(images.cacheClears, 0);
      expect(voice.preference.clears, 0);
      expect(container.read(authStateProvider), isA<Authenticated>());
      vm().clearError();
      expect(container.read(deleteAccountViewModelProvider).hasError, isFalse);
    });
  }
}
