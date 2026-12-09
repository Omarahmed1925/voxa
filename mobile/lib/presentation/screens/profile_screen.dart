import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/auth/attempt_wait.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/delete_account_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/presentation/usage/reset_time.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/form_error_banner.dart';
import 'package:voxa/widgets/password_field.dart';

/// The signed-in user (spec 008 AC15-AC16, AC25): who they are, today's usage
/// against the daily limits, Log out and Delete account. Usage is read again
/// on open and on pull to refresh; a usage failure never blocks Log out.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  static const String title = 'Profile';
  static const String todayHeader = 'Today';
  static const String accountHeader = 'Account';
  static const String dangerHeader = 'Danger zone';
  static const String chatLabel = 'Chat';
  static const String imagesLabel = 'Images';
  static const String imagesOff = 'Images are off';
  static const String imagesOffHint =
      'Image creation is not available right now.';
  static const String nearLimit = 'Almost used up';
  static const String full = 'Used up for today';
  static const String loadingUsage = "Loading today's usage";
  static const String usageError = "Couldn't load today's usage";
  static const String retry = 'Retry';
  static const String logOut = 'Log out';
  static const String deleteAccount = 'Delete account';
  static const String deleteHint =
      'Permanently deletes your account and everything in it.';

  static String usedOf(int used, int limit) => '$used / $limit';
  static String barSemantics(String label, UsageCount count) {
    final base = '$label, ${count.used} of ${count.limit} used';
    if (count.full) return '$base. $full';
    if (count.nearLimit) return '$base. $nearLimit';
    return base;
  }

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    // The counts change with every reply: read them again on open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(usageProvider.notifier).refresh());
    });
  }

  Future<void> _refresh() => ref.read(usageProvider.notifier).refresh();

  Future<void> _logOut() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    AppToast.dismissAll();
    // The router moves to Login once the auth state changes.
    await ref.read(authStateProvider.notifier).logout();
  }

  Future<void> _deleteAccount() async {
    await AppDialog.show<bool>(context, (_) => const DeleteAccountDialog());
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final user = auth is Authenticated ? auth.user : null;
    final usage = ref.watch(usageProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(ProfileScreen.title)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.contentMaxWidth,
              ),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                children: [
                  if (user != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            user.email,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const _SectionTitle(ProfileScreen.todayHeader),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: AnimatedSwitcher(
                      duration: AppMotion.resolve(
                        context,
                        AppMotion.of(context).medium,
                      ),
                      child: _UsageSection(
                        key: ValueKey(_phase(usage)),
                        usage: usage,
                        onRetry: () => unawaited(_refresh()),
                      ),
                    ),
                  ),
                  const _SectionTitle(ProfileScreen.accountHeader),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: AppButton.secondary(
                      label: ProfileScreen.logOut,
                      icon: Icons.logout_outlined,
                      loading: _loggingOut,
                      onPressed: () => unawaited(_logOut()),
                    ),
                  ),
                  // Its own section, set apart and outlined: the filled
                  // danger verb is the dialog's confirm, not this entry.
                  const SizedBox(height: AppSpacing.lg),
                  const _SectionTitle(ProfileScreen.dangerHeader),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          ProfileScreen.deleteHint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton.destructiveOutlined(
                          label: ProfileScreen.deleteAccount,
                          icon: Icons.delete_outline,
                          onPressed: _loggingOut
                              ? null
                              : () => unawaited(_deleteAccount()),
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

  /// Data stays on screen during a refresh: only first load and a failure
  /// without data switch the section.
  static String _phase(AsyncValue<Usage> usage) {
    if (usage.hasValue) return 'data';
    if (usage.hasError) return 'error';
    return 'loading';
  }
}

/// A section title of this page (DESIGN_SYSTEM.md type scale: titleMedium
/// for section titles), stronger than the quiet list-group header.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.lg,
          end: AppSpacing.lg,
          top: AppSpacing.xl,
          bottom: AppSpacing.md,
        ),
        child: Text(
          text,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _UsageSection extends ConsumerWidget {
  const _UsageSection({super.key, required this.usage, required this.onRetry});

  final AsyncValue<Usage> usage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = usage.value;
    if (value == null) {
      if (usage.hasError) return _UsageError(onRetry: onRetry);
      return const _UsageSkeleton();
    }
    final chat = value.chat;
    final image = value.image;
    final resetsAt = value.resetsAt;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chat != null)
          _UsageBar(label: ProfileScreen.chatLabel, count: chat),
        const SizedBox(height: AppSpacing.lg),
        if (!value.imageGenerationEnabled)
          const _ImagesOff()
        else if (image != null)
          _UsageBar(label: ProfileScreen.imagesLabel, count: image),
        if (resetsAt != null) ...[
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.schedule_outlined,
                size: scaledIconSize(context, AppSizes.iconSm),
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  resetsAtLine(context, resetsAt, ref.read(clockProvider)()),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        // A failed refresh keeps the counts and says so quietly.
        if (usage.hasError) ...[
          const SizedBox(height: AppSpacing.md),
          _UsageError(onRetry: onRetry),
        ],
      ],
    );
  }
}

/// One daily limit: label and "x / y", a bar, and from 80 % a status line
/// (icon and text, never color alone). One semantics label for the lot.
class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.label, required this.count});

  final String label;
  final UsageCount count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    final tone = count.full
        ? status.danger
        : count.nearLimit
        ? status.warning
        : null;
    final barColor = tone?.color ?? scheme.primary;
    return Semantics(
      container: true,
      label: ProfileScreen.barSemantics(label, count),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                Text(label, style: theme.textTheme.bodyLarge),
                Text(
                  ProfileScreen.usedOf(count.used, count.limit),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: LinearProgressIndicator(
                value: count.fraction,
                minHeight: AppSpacing.sm,
                color: barColor,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            if (tone != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    count.full ? Icons.block_outlined : Icons.error_outline,
                    size: scaledIconSize(context, AppSizes.iconSm),
                    color: tone.color,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      count.full ? ProfileScreen.full : ProfileScreen.nearLimit,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Images turned off on the server: a calm note, not an error.
class _ImagesOff extends StatelessWidget {
  const _ImagesOff();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '${ProfileScreen.imagesOff}. ${ProfileScreen.imagesOffHint}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: scaledIconSize(context, AppSizes.iconMd),
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ProfileScreen.imagesOff,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    ProfileScreen.imagesOffHint,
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

class _UsageSkeleton extends StatelessWidget {
  const _UsageSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppSkeleton(
      semanticsLabel: ProfileScreen.loadingUsage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UsageBar(
            label: ProfileScreen.chatLabel,
            count: UsageCount(used: 12, limit: 30),
          ),
          SizedBox(height: AppSpacing.lg),
          _UsageBar(
            label: ProfileScreen.imagesLabel,
            count: UsageCount(used: 1, limit: 5),
          ),
        ],
      ),
    );
  }
}

class _UsageError extends StatelessWidget {
  const _UsageError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: scaledIconSize(context, AppSizes.iconSm),
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              ProfileScreen.usageError,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(ProfileScreen.retry),
          ),
        ],
      ),
    );
  }
}

/// Delete account (AC25): explains it is permanent, asks for the password
/// (obscured, with show/hide, validated like Login), and deletes on confirm.
/// Wrong password: inline on the field, the dialog stays. Too many attempts:
/// the wait, and the verb disabled until then. Offline: a note, and the verb
/// tries again.
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key, this.autofocus = false});

  static const String title = 'Delete account?';
  static const String message =
      'This permanently deletes your account, your conversations and your '
      "images. It can't be undone.";
  static const String passwordLabel = 'Password';
  static const String confirm = 'Delete account';
  static const String deletedToast = 'Your account was deleted';

  /// Focus the field on open. Off by default: the warning is read first, and
  /// with large text an early keyboard scrolled the title half out of view.
  final bool autofocus;

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog>
    with AttemptWait {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
    if (_formKey.currentState?.validate() != true) return;
    final vm = ref.read(deleteAccountViewModelProvider.notifier);
    final deleted = await vm.submit(_password.text);
    if (!mounted) return;
    if (deleted) {
      unawaited(HapticFeedback.mediumImpact());
      Navigator.of(context).pop(true);
      return;
    }
    final error = ref.read(deleteAccountViewModelProvider).error;
    if (error == null) return;
    waitIfThrottled(error);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        authErrorMessage(error),
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deleteAccountViewModelProvider);
    final sending = state.isLoading;
    final error = sending ? null : state.error;
    final wrongPassword =
        error is ServerException &&
        error.code == ApiErrorCodes.passwordIncorrect;
    final banner = error == null || wrongPassword
        ? null
        : waitAwareMessage(error);
    return AppDialogFrame(
      title: DeleteAccountDialog.title,
      message: DeleteAccountDialog.message,
      confirmLabel: DeleteAccountDialog.confirm,
      destructive: true,
      loading: sending,
      confirmEnabled: !waiting,
      onCancel: () => Navigator.of(context).pop(false),
      onConfirm: () => unawaited(_submit()),
      body: Form(
        key: _formKey,
        autovalidateMode: _autovalidate,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Room above the field: its label floats up onto the border.
            const SizedBox(height: AppSpacing.sm),
            if (banner != null) ...[
              FormErrorBanner(message: banner),
              const SizedBox(height: AppSpacing.lg),
            ],
            PasswordField(
              controller: _password,
              label: DeleteAccountDialog.passwordLabel,
              autofocus: widget.autofocus,
              enabled: !sending,
              autofillHints: const [AutofillHints.password],
              validator: AuthValidators.loginPassword,
              errorText: wrongPassword ? error.message : null,
              onChanged: (_) => ref
                  .read(deleteAccountViewModelProvider.notifier)
                  .clearError(),
              onFieldSubmitted: (_) {
                if (!waiting) unawaited(_submit());
              },
            ),
          ],
        ),
      ),
    );
  }
}
