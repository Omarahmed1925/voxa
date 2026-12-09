import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/widgets/app_button.dart';

/// Validates the raw input of [AppDialog.input]: an error message, or `null`.
typedef InputValidator = String? Function(String value);

/// Submits the input of [AppDialog.input]: `null` on success (the dialog
/// closes), or an error message to show on the field (the dialog stays open).
typedef InputSubmitter = Future<String?> Function(String value);

/// The app's dialogs (DESIGN_SYSTEM.md, Dialogs). At most two actions:
/// "Cancel" on the leading side and a specific verb on the trailing side.
abstract final class AppDialog {
  static const String cancelLabel = 'Cancel';

  /// A plain confirmation. Resolves `true` only when [confirmLabel] is tapped.
  /// [dismissLabel] replaces "Cancel" where there is nothing to cancel, e.g.
  /// "Not now" on a permission rationale.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    String dismissLabel = cancelLabel,
  }) async {
    final result = await _show<bool>(
      context,
      (_) => AppDialogFrame(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        dismissLabel: dismissLabel,
        onCancel: () => Navigator.of(context, rootNavigator: true).pop(false),
        onConfirm: () => Navigator.of(context, rootNavigator: true).pop(true),
      ),
    );
    return result ?? false;
  }

  /// A confirmation for an action that destroys data. The verb is styled
  /// destructive; Cancel and tapping outside are the safe way out.
  static Future<bool> destructive(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final result = await _show<bool>(
      context,
      (_) => AppDialogFrame(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        destructive: true,
        onCancel: () => Navigator.of(context, rootNavigator: true).pop(false),
        onConfirm: () {
          unawaited(HapticFeedback.lightImpact());
          Navigator.of(context, rootNavigator: true).pop(true);
        },
      ),
    );
    return result ?? false;
  }

  /// A one-field dialog with inline validation (ui-system.md §4B). The field
  /// is prefilled with [initialValue], selected and focused. Errors from
  /// [validator] or [onSubmit] show under the field; the dialog stays open.
  /// Resolves to the submitted value, or `null` when cancelled.
  static Future<String?> input(
    BuildContext context, {
    required String title,
    required String label,
    required String confirmLabel,
    required InputValidator validator,
    String initialValue = '',
    String? message,
    InputSubmitter? onSubmit,
  }) {
    return _show<String>(
      context,
      (_) => InputDialog(
        title: title,
        label: label,
        confirmLabel: confirmLabel,
        validator: validator,
        initialValue: initialValue,
        message: message,
        onSubmit: onSubmit,
      ),
    );
  }

  /// A custom dialog body (built on [AppDialogFrame]) with the shared motion.
  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) =>
      _show(context, builder);

  static Future<T?> _show<T>(BuildContext context, WidgetBuilder builder) {
    final motion = AppMotion.of(context);
    return showDialog<T>(
      context: context,
      builder: builder,
      animationStyle: AnimationStyle(
        duration: AppMotion.resolve(context, motion.medium),
        reverseDuration: AppMotion.resolve(context, motion.short),
        curve: motion.enter,
        reverseCurve: motion.exit,
      ),
    );
  }
}

/// The dialog surface: serif title, one message, Cancel + the verb.
/// Public so the design specimen can render it in place.
class AppDialogFrame extends StatelessWidget {
  const AppDialogFrame({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
    this.message,
    this.body,
    this.destructive = false,
    this.loading = false,
    this.confirmEnabled = true,
    this.dismissLabel = AppDialog.cancelLabel,
  });

  final String title;
  final String? message;

  /// Extra content under the message (the input field).
  final Widget? body;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final bool destructive;
  final bool loading;

  /// `false` disables the verb (e.g. while a wait is running).
  final bool confirmEnabled;

  /// The leading (safe) action's label: "Cancel" unless told otherwise.
  final String dismissLabel;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    final body = this.body;
    return AlertDialog(
      scrollable: true,
      // Fixed insets. Material scales its title and content padding down as
      // text grows (to a third at 200%), even when given explicitly, which left
      // the text almost touching the edge. So the padding lives in our own
      // widgets and Material's is zero.
      titlePadding: EdgeInsets.zero,
      contentPadding: EdgeInsets.zero,
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      constraints: const BoxConstraints(
        minWidth: AppSizes.dialogMinWidth,
        maxWidth: AppSizes.dialogMaxWidth,
      ),
      title: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.xl,
          0,
        ),
        child: Text(title),
      ),
      content: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null) Text(message),
            if (message != null && body != null)
              const SizedBox(height: AppSpacing.lg),
            ?body,
          ],
        ),
      ),
      // When the actions don't fit side by side (large text), they stack
      // with the verb on top.
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        AppButton.tertiary(
          label: dismissLabel,
          onPressed: loading ? null : onCancel,
        ),
        if (destructive)
          AppButton.destructive(
            label: confirmLabel,
            onPressed: confirmEnabled ? onConfirm : null,
            loading: loading,
          )
        else
          AppButton.primary(
            label: confirmLabel,
            onPressed: confirmEnabled ? onConfirm : null,
            loading: loading,
          ),
      ],
    );
  }
}

/// The input dialog's state: validate on submit, then live while editing;
/// never an error on an untouched field; errors announced politely.
class InputDialog extends StatefulWidget {
  const InputDialog({
    super.key,
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.validator,
    this.initialValue = '',
    this.message,
    this.onSubmit,
    this.initialError,
    this.autofocus = true,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final InputValidator validator;
  final String initialValue;
  final String? message;
  final InputSubmitter? onSubmit;

  /// Shows the field already in its error state (design specimen only).
  final String? initialError;

  /// Focus the field on open. Off only where the dialog is shown in place.
  final bool autofocus;

  @override
  State<InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<InputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialValue.length,
        );
  late final FocusNode _focus = FocusNode();
  late String? _error = widget.initialError;
  late bool _validateLive = widget.initialError != null;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setError(String? error) {
    if (error == _error) return;
    setState(() => _error = error);
    if (error != null) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          error,
          Directionality.of(context),
        ),
      );
    }
  }

  void _onChanged(String value) {
    if (_validateLive) _setError(widget.validator(value));
  }

  Future<void> _submit() async {
    if (_submitting) return;
    _validateLive = true;
    final value = _controller.text;
    final error = widget.validator(value);
    _setError(error);
    if (error != null) {
      _focus.requestFocus();
      return;
    }
    final onSubmit = widget.onSubmit;
    if (onSubmit != null) {
      setState(() => _submitting = true);
      final serverError = await onSubmit(value);
      if (!mounted) return;
      setState(() => _submitting = false);
      if (serverError != null) {
        _setError(serverError);
        _focus.requestFocus();
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return AppDialogFrame(
      title: widget.title,
      message: widget.message,
      confirmLabel: widget.confirmLabel,
      loading: _submitting,
      onCancel: () => Navigator.of(context).pop(),
      onConfirm: _submit,
      body: TextField(
        controller: _controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        enabled: !_submitting,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        onChanged: _onChanged,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: error,
          // A non-color cue next to the error text (M3 text fields).
          suffixIcon: error == null ? null : const Icon(Icons.error_outline),
        ),
      ),
    );
  }
}
