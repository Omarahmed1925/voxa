import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/storage/cached_token_storage.dart';
import 'package:voxa/core/storage/secure_token_storage.dart';
import 'package:voxa/core/storage/token_storage.dart';
import 'package:voxa/core/util/client_message_id.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/ai_consent_remote_data_source.dart';
import 'package:voxa/data/data_sources/ai_consent_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/health_remote_data_source.dart';
import 'package:voxa/data/data_sources/health_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/image_remote_data_source.dart';
import 'package:voxa/data/data_sources/image_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/report_remote_data_source.dart';
import 'package:voxa/data/data_sources/report_remote_data_source_impl.dart';
import 'package:voxa/data/data_sources/usage_remote_data_source.dart';
import 'package:voxa/data/data_sources/usage_remote_data_source_impl.dart';
import 'package:voxa/data/images/app_image_cache_manager.dart';
import 'package:voxa/data/images/dio_image_file_service.dart';
import 'package:voxa/data/repositories/ai_consent_repo_impl.dart';
import 'package:voxa/data/repositories/auth_repo_impl.dart';
import 'package:voxa/data/repositories/chat_repo_impl.dart';
import 'package:voxa/data/repositories/conversation_repo_impl.dart';
import 'package:voxa/data/repositories/health_repo_impl.dart';
import 'package:voxa/data/repositories/image_repo_impl.dart';
import 'package:voxa/data/repositories/report_repo_impl.dart';
import 'package:voxa/data/repositories/usage_repo_impl.dart';
import 'package:voxa/data/voice/flutter_tts_output.dart';
import 'package:voxa/data/voice/permission_handler_settings_opener.dart';
import 'package:voxa/data/voice/shared_prefs_tts_preference_store.dart';
import 'package:voxa/data/voice/speech_to_text_input.dart';
import 'package:voxa/domain/repositories/ai_consent_repo.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';
import 'package:voxa/domain/repositories/chat_repo.dart';
import 'package:voxa/domain/repositories/conversation_repo.dart';
import 'package:voxa/domain/repositories/health_repo.dart';
import 'package:voxa/domain/repositories/image_repo.dart';
import 'package:voxa/domain/repositories/report_repo.dart';
import 'package:voxa/domain/repositories/usage_repo.dart';
import 'package:voxa/domain/use_cases/agree_to_ai_use_case.dart';
import 'package:voxa/domain/use_cases/check_backend_health_use_case.dart';
import 'package:voxa/domain/use_cases/create_conversation_use_case.dart';
import 'package:voxa/domain/use_cases/delete_account_use_case.dart';
import 'package:voxa/domain/use_cases/delete_conversation_use_case.dart';
import 'package:voxa/domain/use_cases/get_current_user_use_case.dart';
import 'package:voxa/domain/use_cases/get_messages_use_case.dart';
import 'package:voxa/domain/use_cases/get_usage_use_case.dart';
import 'package:voxa/domain/use_cases/has_stored_session_use_case.dart';
import 'package:voxa/domain/use_cases/list_conversations_use_case.dart';
import 'package:voxa/domain/use_cases/list_images_use_case.dart';
import 'package:voxa/domain/use_cases/login_use_case.dart';
import 'package:voxa/domain/use_cases/logout_use_case.dart';
import 'package:voxa/domain/use_cases/register_use_case.dart';
import 'package:voxa/domain/use_cases/rename_conversation_use_case.dart';
import 'package:voxa/domain/use_cases/report_content_use_case.dart';
import 'package:voxa/domain/use_cases/send_message_use_case.dart';
import 'package:voxa/domain/use_cases/stream_message_use_case.dart';
import 'package:voxa/domain/voice/app_settings_opener.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';
import 'package:voxa/domain/voice/tts_preference_store.dart';

// The dependency graph lives here and only here. Implementations are wired once;
// everything else depends on the abstractions. Tests swap any layer with overrides.

// ---- core ----

/// Secure storage behind an in-memory cache: one platform read per token per
/// app run, written through on save and clear.
final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => CachedTokenStorage(const SecureTokenStorage()),
);

/// The clock for relative dates ("Today", "Yesterday"); tests pin it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final sessionEventsProvider = Provider<SessionEvents>((ref) {
  final events = SessionEvents();
  ref.onDispose(events.dispose);
  return events;
});

// ---- network ----

/// Used only by the auth interceptor to refresh tokens (no auth interceptor).
final refreshDioProvider = Provider<Dio>((ref) {
  final dio = DioFactory.createRefreshClient(baseUrl: AppConfig.apiBaseUrl);
  ref.onDispose(dio.close);
  return dio;
});

final dioProvider = Provider<Dio>((ref) {
  final dio = DioFactory.create(
    baseUrl: AppConfig.apiBaseUrl,
    refreshClient: ref.watch(refreshDioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    sessionEvents: ref.watch(sessionEventsProvider),
  );
  ref.onDispose(dio.close);
  return dio;
});

final webServicesProvider = Provider<WebServices>(
  (ref) => WebServices(dio: ref.watch(dioProvider)),
);

// ---- health ----

final healthRemoteDataSourceProvider = Provider<HealthRemoteDataSource>(
  (ref) =>
      HealthRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final healthRepoProvider = Provider<HealthRepo>(
  (ref) => HealthRepoImpl(
    remoteDataSource: ref.watch(healthRemoteDataSourceProvider),
  ),
);

final checkBackendHealthUseCaseProvider = Provider<CheckBackendHealthUseCase>(
  (ref) => CheckBackendHealthUseCase(healthRepo: ref.watch(healthRepoProvider)),
);

// ---- auth ----

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>(
  (ref) =>
      AuthRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final authRepoProvider = Provider<AuthRepo>(
  (ref) => AuthRepoImpl(
    remoteDataSource: ref.watch(authRemoteDataSourceProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  ),
);

final registerUseCaseProvider = Provider<RegisterUseCase>(
  (ref) => RegisterUseCase(authRepo: ref.watch(authRepoProvider)),
);

final loginUseCaseProvider = Provider<LoginUseCase>(
  (ref) => LoginUseCase(authRepo: ref.watch(authRepoProvider)),
);

final logoutUseCaseProvider = Provider<LogoutUseCase>(
  (ref) => LogoutUseCase(authRepo: ref.watch(authRepoProvider)),
);

final deleteAccountUseCaseProvider = Provider<DeleteAccountUseCase>(
  (ref) => DeleteAccountUseCase(authRepo: ref.watch(authRepoProvider)),
);

final getCurrentUserUseCaseProvider = Provider<GetCurrentUserUseCase>(
  (ref) => GetCurrentUserUseCase(authRepo: ref.watch(authRepoProvider)),
);

final hasStoredSessionUseCaseProvider = Provider<HasStoredSessionUseCase>(
  (ref) => HasStoredSessionUseCase(authRepo: ref.watch(authRepoProvider)),
);

// ---- conversations ----

final conversationRemoteDataSourceProvider =
    Provider<ConversationRemoteDataSource>(
      (ref) => ConversationRemoteDataSourceImpl(
        webServices: ref.watch(webServicesProvider),
      ),
    );

final conversationRepoProvider = Provider<ConversationRepo>(
  (ref) => ConversationRepoImpl(
    remoteDataSource: ref.watch(conversationRemoteDataSourceProvider),
  ),
);

final listConversationsUseCaseProvider = Provider<ListConversationsUseCase>(
  (ref) => ListConversationsUseCase(
    conversationRepo: ref.watch(conversationRepoProvider),
  ),
);

final createConversationUseCaseProvider = Provider<CreateConversationUseCase>(
  (ref) => CreateConversationUseCase(
    conversationRepo: ref.watch(conversationRepoProvider),
  ),
);

final renameConversationUseCaseProvider = Provider<RenameConversationUseCase>(
  (ref) => RenameConversationUseCase(
    conversationRepo: ref.watch(conversationRepoProvider),
  ),
);

final deleteConversationUseCaseProvider = Provider<DeleteConversationUseCase>(
  (ref) => DeleteConversationUseCase(
    conversationRepo: ref.watch(conversationRepoProvider),
  ),
);

// ---- chat ----

final chatRemoteDataSourceProvider = Provider<ChatRemoteDataSource>(
  (ref) =>
      ChatRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final chatRepoProvider = Provider<ChatRepo>(
  (ref) =>
      ChatRepoImpl(remoteDataSource: ref.watch(chatRemoteDataSourceProvider)),
);

final getMessagesUseCaseProvider = Provider<GetMessagesUseCase>(
  (ref) => GetMessagesUseCase(chatRepo: ref.watch(chatRepoProvider)),
);

final sendMessageUseCaseProvider = Provider<SendMessageUseCase>(
  (ref) => SendMessageUseCase(chatRepo: ref.watch(chatRepoProvider)),
);

final streamMessageUseCaseProvider = Provider<StreamMessageUseCase>(
  (ref) => StreamMessageUseCase(chatRepo: ref.watch(chatRepoProvider)),
);

/// A new `clientMessageId` per send (tests override it for fixed ids).
final clientMessageIdProvider = Provider<String Function()>(
  (ref) => newClientMessageId,
);

// ---- images (stage 7) ----

final imageRemoteDataSourceProvider = Provider<ImageRemoteDataSource>(
  (ref) =>
      ImageRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final imageRepoProvider = Provider<ImageRepo>(
  (ref) =>
      ImageRepoImpl(remoteDataSource: ref.watch(imageRemoteDataSourceProvider)),
);

// ---- reports and AI consent (release, spec 010) ----

final reportRemoteDataSourceProvider = Provider<ReportRemoteDataSource>(
  (ref) =>
      ReportRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final reportRepoProvider = Provider<ReportRepo>(
  (ref) => ReportRepoImpl(
    remoteDataSource: ref.watch(reportRemoteDataSourceProvider),
  ),
);

final reportContentUseCaseProvider = Provider<ReportContentUseCase>(
  (ref) => ReportContentUseCase(reportRepo: ref.watch(reportRepoProvider)),
);

final aiConsentRemoteDataSourceProvider = Provider<AiConsentRemoteDataSource>(
  (ref) => AiConsentRemoteDataSourceImpl(
    webServices: ref.watch(webServicesProvider),
  ),
);

final aiConsentRepoProvider = Provider<AiConsentRepo>(
  (ref) => AiConsentRepoImpl(
    remoteDataSource: ref.watch(aiConsentRemoteDataSourceProvider),
  ),
);

final agreeToAiUseCaseProvider = Provider<AgreeToAiUseCase>(
  (ref) => AgreeToAiUseCase(aiConsentRepo: ref.watch(aiConsentRepoProvider)),
);

// ---- usage and flags (stage 8) ----

final usageRemoteDataSourceProvider = Provider<UsageRemoteDataSource>(
  (ref) =>
      UsageRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final usageRepoProvider = Provider<UsageRepo>(
  (ref) =>
      UsageRepoImpl(remoteDataSource: ref.watch(usageRemoteDataSourceProvider)),
);

final getUsageUseCaseProvider = Provider<GetUsageUseCase>(
  (ref) => GetUsageUseCase(usageRepo: ref.watch(usageRepoProvider)),
);

final listImagesUseCaseProvider = Provider<ListImagesUseCase>(
  (ref) => ListImagesUseCase(imageRepo: ref.watch(imageRepoProvider)),
);

/// Disk and memory cache of generated images, fetched through the app's Dio
/// (the auth interceptor adds the token; the cache key never holds it).
final imageCacheManagerProvider = Provider<BaseCacheManager>(
  (ref) => AppImageCacheManager(
    fileService: DioImageFileService(
      ref.watch(dioProvider),
      baseUrl: AppConfig.apiBaseUrl,
    ),
  ),
);

/// The image for an API image path, decoded at most [cacheWidth] pixels wide
/// in memory (Gallery tiles). Tests swap it for in-memory images.
typedef ApiImageProvider = ImageProvider Function(
  String path, {
  int? cacheWidth,
});

final apiImageProvider = Provider<ApiImageProvider>((ref) {
  final cacheManager = ref.watch(imageCacheManagerProvider);
  return (path, {cacheWidth}) => ResizeImage.resizeIfNeeded(
    cacheWidth,
    null,
    CachedNetworkImageProvider(
      '${AppConfig.apiBaseUrl}$path',
      cacheManager: cacheManager,
    ),
  );
});

/// Forgets every cached image, on disk and in memory (logout).
final clearImageCacheProvider = Provider<Future<void> Function()>((ref) {
  final cacheManager = ref.watch(imageCacheManagerProvider);
  return () async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await cacheManager.emptyCache();
  };
});

// ---- voice ----
// Platform speech services; widgets and view models see only the interfaces.

/// One recognizer for the app run (the plugin is initialized once).
final speechInputProvider = Provider<SpeechInput>((ref) => SpeechToTextInput());

final speechOutputProvider = Provider<SpeechOutput>(
  (ref) => FlutterTtsOutput(),
);

final appSettingsOpenerProvider = Provider<AppSettingsOpener>(
  (ref) => const PermissionHandlerSettingsOpener(),
);

final ttsPreferenceStoreProvider = Provider<TtsPreferenceStore>(
  (ref) => const SharedPrefsTtsPreferenceStore(),
);
