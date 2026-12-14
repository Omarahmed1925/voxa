import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/legal/privacy_link.dart';
import 'package:voxa/presentation/providers/ai_consent_view_model.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/form_error_banner.dart';

export 'package:voxa/presentation/legal/privacy_link.dart'
    show UrlOpener, urlOpenerProvider;

/// First-use AI consent (spec 010 AC8, Apple 5.1.2(i)): before the first
/// chat, voice or image request, says plainly that replies come from Google
/// Gemini and what is sent to it. "Agree and continue" records the choice on
/// the server and opens the chat ([next]); "Not now" goes back, and the rest of
/// the app (Home, Gallery, Profile, delete account, sign out) keeps working.
class AiConsentScreen extends ConsumerWidget {
  const AiConsentScreen({super.key, this.next});

  /// The chat to open after agreeing; `null` returns to where the user was.
  final String? next;

  static const String title = 'Before you chat';
  static const String intro =
      'Voxa’s replies and images are made by Gemini, an AI service from '
      'Google. To answer you, Voxa sends Google:';
  static const String messagesTitle = 'Your messages';
  static const String messagesBody =
      'What you type, and what you say once your phone has turned it into '
      'text.';
  static const String contextTitle = 'The recent conversation';
  static const String contextBody =
      'Earlier messages of the same chat, so the reply fits.';
  static const String imagesTitle = 'Image requests';
  static const String imagesBody = 'The description of each image you ask for.';

  /// Gemini API terms (round-2 store review): what the free tier allows.
  static const String geminiUse =
      'On the free Gemini API tier, Google may use this content to improve '
      'its products and human reviewers may read it, so don’t share anything '
      'private.';
  static const String notSentTitle = 'Never sent to Google by Voxa';
  static const String notSentBody =
      'Your email, your password and recordings of your voice. Speech is '
      'turned into text by your phone’s own speech service (Google on '
      'Android, Apple on iOS).';
  static const String storage =
      'Voxa keeps your chats so you can come back to them. You can delete a '
      'chat, or your whole account, at any time.';
  static const String privacy = 'Read the privacy policy';
  static const String agree = 'Agree and continue';
  static const String notNow = 'Not now';
  static const String failed =
      'Couldn’t save your choice. Check your connection and try again.';
  static const String privacyFailed = PrivacyLink.failed;
  static const String declined =
      'Chat stays off until you agree. Everything else still works.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saving = ref.watch(aiConsentViewModelProvider);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    Future<void> onAgree() async {
      final ok = await ref.read(aiConsentViewModelProvider.notifier).agree();
      if (!ok || !context.mounted) return;
      final next = this.next;
      if (next != null) {
        context.pushReplacement(next);
      } else if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.home);
      }
    }

    void onNotNow() {
      AppToast.info(context, declined);
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.home);
      }
    }

    Future<void> onPrivacy() => PrivacyLink.open(context, ref);

    // Back (arrow or system) is the same choice as "Not now", with its note
    // (round-2 UX review).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onNotNow();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text(title)),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.formMaxWidth,
              ),
              child: Column(
                children: [
                  Expanded(
                    // A short page: built whole (not lazily), so screen readers
                    // can reach every line.
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.md,
                        AppSpacing.xl,
                        AppSpacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(intro, style: theme.textTheme.bodyLarge),
                          const SizedBox(height: AppSpacing.lg),
                          const _SentItem(
                            icon: Icons.chat_bubble_outline,
                            title: messagesTitle,
                            body: messagesBody,
                          ),
                          const _SentItem(
                            icon: Icons.forum_outlined,
                            title: contextTitle,
                            body: contextBody,
                          ),
                          const _SentItem(
                            icon: Icons.image_outlined,
                            title: imagesTitle,
                            body: imagesBody,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(geminiUse, style: muted),
                          const SizedBox(height: AppSpacing.lg),
                          Semantics(
                            header: true,
                            child: Text(
                              notSentTitle,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(notSentBody, style: muted),
                          const SizedBox(height: AppSpacing.lg),
                          Text(storage, style: muted),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: AppButton.tertiary(
                              label: privacy,
                              icon: Icons.open_in_new,
                              onPressed: () => unawaited(onPrivacy()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.sm,
                      AppSpacing.xl,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (saving.hasError) ...[
                          const FormErrorBanner(message: failed),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        AppButton.primary(
                          label: agree,
                          loading: saving.isLoading,
                          onPressed: () => unawaited(onAgree()),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        AppButton.tertiary(
                          label: notNow,
                          onPressed: saving.isLoading ? null : onNotNow,
                        ),
                      ],
                    ),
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

/// One kind of data that is sent: an icon naming it, a title and one line.
class _SentItem extends StatelessWidget {
  const _SentItem({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // titleMedium's line is as tall as the icon: they align.
            Icon(
              icon,
              size: AppSizes.iconMd,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
