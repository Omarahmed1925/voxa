import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/presentation/auth/attempt_wait.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/login_view_model.dart';
import 'package:voxa/widgets/app_text_field.dart';
import 'package:voxa/widgets/auth_form_layout.dart';
import 'package:voxa/widgets/auth_header.dart';
import 'package:voxa/widgets/form_error_banner.dart';
import 'package:voxa/widgets/password_field.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  static const String headline = 'Log in to your account';
  static const String accountDeleted = 'Your account was deleted';
  static const String noAccount = "Don't have an account?";
  static const String signUp = 'Sign up';

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with AttemptWait {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;
  bool _showSessionEnded = false;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authStateProvider);
    _showSessionEnded = auth is Unauthenticated && auth.sessionEnded;
    if (auth is Unauthenticated && auth.accountDeleted) {
      // A one-time neutral confirmation (spec 008 AC26).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppToast.info(context, LoginScreen.accountDeleted);
        ref.read(authStateProvider.notifier).accountDeletedNoticeShown();
      });
    }
    if (_showSessionEnded) {
      // Shown once: coming back to Login later does not repeat it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(authStateProvider.notifier).sessionEndedNoticeShown();
        }
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (waiting) return;
    setState(() {
      // Validate on submit first, then live while the user fixes the fields.
      _autovalidateMode = AutovalidateMode.onUserInteraction;
      _showSessionEnded = false;
    });
    if (_formKey.currentState?.validate() != true) return;
    TextInput.finishAutofillContext();
    ref
        .read(loginViewModelProvider.notifier)
        .submit(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      loginViewModelProvider,
      (_, next) => waitIfThrottled(next.error),
    );
    final state = ref.watch(loginViewModelProvider);
    final loading = state.isLoading;
    final error = loading ? null : state.error;

    return AuthFormLayout(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      children: [
        const AuthHeader(headline: LoginScreen.headline),
        const SizedBox(height: AppSpacing.section),
        if (_showSessionEnded) ...[
          const FormErrorBanner(
            message: ApiErrorCodes.sessionEndedMessage,
            isError: false,
          ),
          const SizedBox(height: AppSpacing.item),
        ],
        if (error != null) ?_errorBanner(error),
        AppTextField.email(
          controller: _emailController,
          enabled: !loading,
          validator: AuthValidators.email,
        ),
        const SizedBox(height: AppSpacing.item),
        PasswordField(
          controller: _passwordController,
          enabled: !loading,
          validator: AuthValidators.loginPassword,
          onFieldSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.section),
        AppButton.primary(
          label: 'Log in',
          loading: loading,
          onPressed: waiting ? null : _submit,
        ),
        const SizedBox(height: AppSpacing.small),
        // Plain question plus a "Sign up" button (009 carry-forward): at 200%
        // text the button moves to its own line whole, never leaving "up"
        // alone.
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              LoginScreen.noAccount,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            TextButton(
              onPressed: loading ? null : () => context.go(AppRoutes.register),
              child: const Text(LoginScreen.signUp),
            ),
          ],
        ),
      ],
    );
  }

  /// Wrong credentials are never attached to one field: that would reveal
  /// which part was wrong. A throttle says how long to wait, counting down,
  /// and goes when the wait ends. Clear of the Email field's floating label.
  Widget? _errorBanner(Object error) {
    final message = waitAwareMessage(error);
    if (message == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: FormErrorBanner(message: message),
    );
  }
}
