import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/presentation/auth/attempt_wait.dart';
import 'package:voxa/presentation/providers/delete_account_view_model.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/form_error_banner.dart';
import 'package:voxa/widgets/password_field.dart';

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
