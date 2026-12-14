import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/util/breakable_email.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/legal/privacy_link.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/profile/delete_account_dialog.dart';
import 'package:voxa/presentation/profile/profile_usage_section.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_toast.dart';

export 'package:voxa/presentation/profile/delete_account_dialog.dart';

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
                          // Breaks after '@' or '.' at 200% text, never
                          // mid-word; screen readers hear the plain address.
                          Semantics(
                            container: true,
                            label: user.email,
                            child: ExcludeSemantics(
                              child: Text(
                                breakableEmail(user.email),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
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
                      child: ProfileUsageSection(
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
                  // Spec 010 round 2 (Play User Data, Apple 5.1.1(i)): the
                  // privacy policy stays one tap away after the first chat.
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text(PrivacyLink.label),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => unawaited(PrivacyLink.open(context, ref)),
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
