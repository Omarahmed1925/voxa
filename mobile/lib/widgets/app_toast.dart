import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_elevation.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/toast_colors.dart';

/// The one action a toast may carry (e.g. "Retry").
@immutable
class ToastAction {
  const ToastAction(this.label, this.onPressed);

  final String label;
  final VoidCallback onPressed;
}

enum ToastKind { success, info, warning, error }

/// App-wide feedback (DESIGN_SYSTEM.md §7 Toast; ui-system.md §6). Replaces
/// SnackBars: one neutral "ink" toast at the top of the screen below the safe
/// area, status shown by the icon color, swipe up to dismiss, auto-dismissed
/// (longer with an action), one at a time (a new toast replaces the current
/// one), announced to screen readers. Never use it for a decision that needs
/// an answer: that is an `AppDialog`.
abstract final class AppToast {
  static void success(
    BuildContext context,
    String message, {
    ToastAction? action,
    Duration? duration,
  }) => show(context, ToastKind.success, message, action, duration);

  static void info(
    BuildContext context,
    String message, {
    ToastAction? action,
    Duration? duration,
  }) => show(context, ToastKind.info, message, action, duration);

  static void warning(
    BuildContext context,
    String message, {
    ToastAction? action,
    Duration? duration,
  }) => show(context, ToastKind.warning, message, action, duration);

  /// [polite]: announce without interrupting (a background failure the user
  /// did not just wait for, e.g. a rename that failed after the dialog closed).
  static void error(
    BuildContext context,
    String message, {
    ToastAction? action,
    Duration? duration,
    bool polite = false,
  }) => show(context, ToastKind.error, message, action, duration, polite);

  static void show(
    BuildContext context,
    ToastKind kind,
    String message, [
    ToastAction? action,
    Duration? duration,
    bool polite = false,
  ]) {
    final motion = AppMotion.of(context);
    _ToastHost.of(context).add(
      _ToastData(
        kind: kind,
        message: message,
        action: action,
        duration:
            duration ??
            (action == null
                ? motion.toastVisible
                : motion.toastVisibleWithAction),
      ),
    );
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
        assertiveness: kind == ToastKind.error && !polite
            ? Assertiveness.assertive
            : Assertiveness.polite,
      ),
    );
  }

  /// Removes every toast at once (sign-out, tests).
  static void dismissAll() => _ToastHost.instance?.clear();
}

class _ToastData {
  _ToastData({
    required this.kind,
    required this.message,
    required this.action,
    required this.duration,
  }) : id = _nextId++;

  static int _nextId = 0;

  final int id;
  final ToastKind kind;
  final String message;
  final ToastAction? action;
  final Duration duration;
}

/// Owns the single overlay entry that shows the current toast.
class _ToastHost {
  _ToastHost._(this._overlay);

  static _ToastHost? instance;

  static _ToastHost of(BuildContext context) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final current = instance;
    if (current != null && current._overlay == overlay && current._alive) {
      return current;
    }
    current?.clear();
    return instance = _ToastHost._(overlay);
  }

  final OverlayState _overlay;
  final List<_ToastData> _toasts = [];
  OverlayEntry? _entry;

  bool get _alive => _overlay.mounted;

  /// Replaces the oldest toast once [AppSizes.maxVisibleToasts] (one) are
  /// shown, so a new message never queues behind a stale one.
  void add(_ToastData toast) {
    while (_toasts.length >= AppSizes.maxVisibleToasts) {
      _toasts.removeAt(0);
    }
    _toasts.add(toast);
    final entry = _entry;
    if (entry == null) {
      _overlay.insert(_entry = OverlayEntry(builder: _build));
    } else {
      entry.markNeedsBuild();
    }
  }

  void remove(int id) {
    _toasts.removeWhere((t) => t.id == id);
    if (_toasts.isEmpty) {
      _removeEntry();
    } else {
      _entry?.markNeedsBuild();
    }
  }

  void clear() {
    _toasts.clear();
    _removeEntry();
  }

  void _removeEntry() {
    final entry = _entry;
    _entry = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  Widget _build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + AppSpacing.sm;
    return Positioned(
      top: top,
      left: AppSpacing.lg,
      right: AppSpacing.lg,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.toastMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final toast in _toasts)
                Padding(
                  key: ValueKey(toast.id),
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _AnimatedToast(
                    data: toast,
                    onDismissed: () => remove(toast.id),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entrance (fade + small drop), timed exit, swipe-up dismiss.
class _AnimatedToast extends StatefulWidget {
  const _AnimatedToast({required this.data, required this.onDismissed});

  final _ToastData data;
  final VoidCallback onDismissed;

  @override
  State<_AnimatedToast> createState() => _AnimatedToastState();
}

class _AnimatedToastState extends State<_AnimatedToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final motion = AppMotion.of(context);
    _controller
      ..duration = AppMotion.resolve(context, motion.medium)
      ..reverseDuration = AppMotion.resolve(context, motion.short);
    unawaited(_controller.forward());
    _timer = Timer(widget.data.duration, _close);
  }

  Future<void> _close() async {
    if (!mounted) return;
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.of(context);
    final curved = CurvedAnimation(
      parent: _controller,
      curve: motion.enter,
      reverseCurve: motion.exit,
    );
    return Dismissible(
      key: ValueKey('toast-${widget.data.id}'),
      direction: DismissDirection.up,
      onDismissed: (_) => widget.onDismissed(),
      child: FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: curved.drive(
            Tween(begin: const Offset(0, -0.25), end: Offset.zero),
          ),
          child: ToastCard(
            kind: widget.data.kind,
            message: widget.data.message,
            action: widget.data.action,
            onAction: () {
              _timer?.cancel();
              widget.data.action?.onPressed();
              widget.onDismissed();
            },
          ),
        ),
      ),
    );
  }
}

/// The toast surface: the inverse-surface "ink" card. Public so the design
/// specimen can show every kind in place; feature code calls `AppToast.*`.
class ToastCard extends StatelessWidget {
  const ToastCard({
    super.key,
    required this.kind,
    required this.message,
    this.action,
    this.onAction,
  });

  final ToastKind kind;
  final String message;
  final ToastAction? action;
  final VoidCallback? onAction;

  static IconData iconFor(ToastKind kind) => switch (kind) {
    ToastKind.success => Icons.check_circle_outline,
    ToastKind.info => Icons.info_outline,
    ToastKind.warning => Icons.warning_amber_outlined,
    ToastKind.error => Icons.error_outline,
  };

  /// The icon color: the only place the status shows.
  static Color iconColorFor(ToastColors colors, ToastKind kind) =>
      switch (kind) {
        ToastKind.success => colors.success,
        ToastKind.info => colors.info,
        ToastKind.warning => colors.warning,
        ToastKind.error => colors.error,
      };

  /// Neutral for every kind; an error gets the faintly tinted surface.
  static Color surfaceFor(ToastColors colors, ToastKind kind) =>
      kind == ToastKind.error ? colors.errorSurface : colors.surface;

  /// From this text scale on, the action sits under the message.
  static const double stackActionTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ToastColors.of(context);
    final toastAction = action;
    // Large text (>= 1.3x, as list rows): the action moves under the
    // message, so the message keeps a readable width instead of breaking
    // words beside a wide button.
    final stacked =
        toastAction != null &&
        MediaQuery.textScalerOf(context).scale(1) >= stackActionTextScale;
    final icon = Icon(
      iconFor(kind),
      color: iconColorFor(colors, kind),
      size: AppSizes.iconMd,
    );
    const gap = SizedBox(width: AppSpacing.md);
    final message = Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Text(
          this.message,
          style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurface),
        ),
      ),
    );
    final button = toastAction == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
            child: TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: colors.action,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              child: Text(toastAction.label),
            ),
          );
    return Material(
      color: surfaceFor(colors, kind),
      elevation: AppElevation.level2,
      shadowColor: theme.colorScheme.shadow,
      borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // One height with or without an action: the 48dp action button fits
        // inside the minimum height instead of stretching the card.
        constraints: const BoxConstraints(minHeight: AppSizes.toastMinHeight),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: AppSpacing.lg,
            end: toastAction == null || stacked ? AppSpacing.lg : AppSpacing.xs,
            top: AppSpacing.xs,
            bottom: AppSpacing.xs,
          ),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [icon, gap, message]),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: button,
                    ),
                  ],
                )
              : Row(children: [icon, gap, message, ?button]),
        ),
      ),
    );
  }
}
