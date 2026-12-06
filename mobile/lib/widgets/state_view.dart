import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/widgets/app_button.dart';

/// A full-area state (DESIGN_SYSTEM.md, States): icon, one serif line, an
/// optional supporting line, and one next action. Used for empty and error;
/// loading is a skeleton, never this.
class StateView extends StatelessWidget {
  const StateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.actionVariant = AppButtonVariant.secondary,
    this.actionLoading = false,
    this.isError = false,
  });

  /// Nothing here yet; [actionLabel] is the next step (e.g. "New chat").
  /// When it is the screen's only action, pass [AppButtonVariant.primary].
  const StateView.empty({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.actionVariant = AppButtonVariant.secondary,
    this.actionLoading = false,
  }) : isError = false;

  /// Loading failed and there is nothing to show; [onAction] retries.
  const StateView.error({
    super.key,
    required this.title,
    this.message,
    this.actionLabel = retryLabel,
    required this.onAction,
    this.icon = Icons.cloud_off_outlined,
    this.actionIcon = Icons.refresh_outlined,
    this.actionLoading = false,
  }) : isError = true,
       actionVariant = AppButtonVariant.secondary;

  static const String retryLabel = 'Retry';

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final AppButtonVariant actionVariant;

  /// The action is running (e.g. creating the first chat): spinner, no taps.
  final bool actionLoading;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Errors are announced when they appear; empty states are not news.
      liveRegion: isError,
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSizes.formMaxWidth,
                ),
                child: _content(context),
              ),
            ),
          );
          // Inside a list: as tall as its content.
          if (!constraints.maxHeight.isFinite) return content;
          // A bounded area: centered, and scrollable at large text.
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: content,
            ),
          );
        },
      ),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final message = this.message;
    final actionLabel = this.actionLabel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: AppSizes.stateIcon,
          color: isError ? scheme.error : scheme.onSurfaceVariant,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: AppSpacing.xl),
          AppButton(
            variant: actionVariant,
            label: actionLabel,
            icon: actionIcon,
            onPressed: onAction,
            loading: actionLoading,
          ),
        ],
      ],
    );
  }
}

/// Switches between loading → content → empty → error with one short fade,
/// keyed by the kind of state (ui-system.md §7). Loading shows nothing for
/// `AppMotion.loadingDelay`, then [loading] (a skeleton). A refresh with data
/// on screen keeps the data visible.
class AsyncStateSwitcher<T> extends StatelessWidget {
  const AsyncStateSwitcher({
    super.key,
    required this.value,
    required this.loading,
    required this.data,
    required this.error,
    this.isEmpty,
    this.empty,
  });

  final AsyncValue<T> value;
  final WidgetBuilder loading;
  final Widget Function(BuildContext context, T data) data;
  final Widget Function(BuildContext context, Object error) error;
  final bool Function(T data)? isEmpty;
  final WidgetBuilder? empty;

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.of(context);
    final (ViewStateKind kind, Widget child) = _resolve(context);
    return AnimatedSwitcher(
      duration: AppMotion.resolve(context, motion.medium),
      switchInCurve: motion.enter,
      switchOutCurve: motion.exit,
      child: KeyedSubtree(key: ValueKey(kind), child: child),
    );
  }

  (ViewStateKind, Widget) _resolve(BuildContext context) {
    final value = this.value;
    if (value.hasValue) {
      final T current = value.requireValue;
      final empty = this.empty;
      if (empty != null && (isEmpty?.call(current) ?? false)) {
        return (ViewStateKind.empty, empty(context));
      }
      return (ViewStateKind.data, data(context, current));
    }
    if (value.hasError) {
      return (ViewStateKind.error, error(context, value.error!));
    }
    return (ViewStateKind.loading, DelayedReveal(child: loading(context)));
  }
}

enum ViewStateKind { loading, data, empty, error }

/// Shows [child] only after `AppMotion.loadingDelay`, so a fast load never
/// flashes a skeleton.
class DelayedReveal extends StatefulWidget {
  const DelayedReveal({super.key, required this.child});

  final Widget child;

  @override
  State<DelayedReveal> createState() => _DelayedRevealState();
}

class _DelayedRevealState extends State<DelayedReveal> {
  Timer? _timer;
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer(AppMotion.of(context).loadingDelay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _visible ? widget.child : const SizedBox.shrink();
}
