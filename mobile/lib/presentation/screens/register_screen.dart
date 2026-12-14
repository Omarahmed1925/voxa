import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/presentation/legal/privacy_link.dart';
import 'package:voxa/presentation/auth/attempt_wait.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/presentation/providers/register_view_model.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_text_field.dart';
import 'package:voxa/widgets/auth_form_layout.dart';
import 'package:voxa/widgets/auth_header.dart';
import 'package:voxa/widgets/form_error_banner.dart';
import 'package:voxa/widgets/password_field.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  static const String headline = 'Create your account';
  static const String haveAccount = 'Already have an account?';
  static const String logIn = 'Log in';

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with AttemptWait {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  /// The email the server reported as taken; shown under the Email field until
  /// the user changes it.
  String? _takenEmail;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (waiting) return;
    setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
    if (_formKey.currentState?.validate() != true) return;
    TextInput.finishAutofillContext();
    ref
        .read(registerViewModelProvider.notifier)
        .submit(
          displayName: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  String? _validateEmail(String? value) {
    final formatError = AuthValidators.email(value);
    if (formatError != null) return formatError;
    final taken = _takenEmail;
    return taken != null && (value ?? '').trim() == taken
        ? ApiErrorCodes.friendlyMessage(ApiErrorCodes.emailTaken)
        : null;
  }

  static bool _isEmailTaken(Object? error) =>
      error is ServerException && error.code == ApiErrorCodes.emailTaken;

  @override
  Widget build(BuildContext context) {
    ref.listen(registerViewModelProvider, (_, next) {
      waitIfThrottled(next.error);
      if (_isEmailTaken(next.error)) {
        _takenEmail = _emailController.text.trim();
        _formKey.currentState?.validate();
      }
    });
    final state = ref.watch(registerViewModelProvider);
    final loading = state.isLoading;
    final error = loading ? null : state.error;

    return AuthFormLayout(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      children: [
        const AuthHeader(headline: RegisterScreen.headline),
        const SizedBox(height: AppSpacing.section),
        // EMAIL_TAKEN is shown on the Email field instead.
        if (error != null && !_isEmailTaken(error))
          if (waitAwareMessage(error) case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              child: FormErrorBanner(message: message),
            ),
        AppTextField.name(
          controller: _nameController,
          enabled: !loading,
          validator: AuthValidators.displayName,
        ),
        const SizedBox(height: AppSpacing.item),
        AppTextField.email(
          controller: _emailController,
          enabled: !loading,
          forNewAccount: true,
          validator: _validateEmail,
        ),
        const SizedBox(height: AppSpacing.item),
        PasswordField(
          controller: _passwordController,
          enabled: !loading,
          validator: AuthValidators.newPassword,
          helperText: AuthValidators.newPasswordHint,
          autofillHints: const [AutofillHints.newPassword],
          onFieldSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.section),
        AppButton.primary(
          label: 'Create account',
          loading: loading,
          onPressed: waiting ? null : _submit,
        ),
        const SizedBox(height: AppSpacing.small),
        // As on Login (round-2 self-check): the question, then a "Log in"
        // button that wraps whole at 200% text, never leaving "in" alone.
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              RegisterScreen.haveAccount,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            TextButton(
              onPressed: loading ? null : () => context.go(AppRoutes.login),
              child: const Text(RegisterScreen.logIn),
            ),
          ],
        ),
        // Spec 010 round 2: the policy is readable before an account exists.
        Center(
          child: TextButton.icon(
            onPressed: () => unawaited(PrivacyLink.open(context, ref)),
            icon: const Icon(Icons.open_in_new),
            label: const Text(PrivacyLink.label),
          ),
        ),
      ],
    );
  }
}
