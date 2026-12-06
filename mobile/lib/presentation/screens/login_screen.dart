import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/login_view_model.dart';
import 'package:voxa/presentation/widgets/auth_form_layout.dart';
import 'package:voxa/presentation/widgets/form_error_banner.dart';
import 'package:voxa/presentation/widgets/password_field.dart';
import 'package:voxa/presentation/widgets/submit_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  static const String appName = 'Voxa';

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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
    final state = ref.watch(loginViewModelProvider);
    final loading = state.isLoading;
    final error = loading ? null : state.error;
    final textTheme = Theme.of(context).textTheme;

    return AuthFormLayout(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      children: [
        Text(
          LoginScreen.appName,
          style: textTheme.displayMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.section),
        if (_showSessionEnded) ...[
          const FormErrorBanner(
            message: ApiErrorCodes.sessionEndedMessage,
            isError: false,
          ),
          const SizedBox(height: AppSpacing.item),
        ],
        if (error != null) ...[
          FormErrorBanner(message: _messageFor(error)),
          const SizedBox(height: AppSpacing.item),
        ],
        TextFormField(
          controller: _emailController,
          enabled: !loading,
          decoration: const InputDecoration(labelText: 'Email'),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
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
        SubmitButton(label: 'Log in', loading: loading, onPressed: _submit),
        const SizedBox(height: AppSpacing.small),
        TextButton(
          onPressed: loading ? null : () => context.go(AppRoutes.register),
          child: const Text("Don't have an account? Sign up"),
        ),
      ],
    );
  }

  /// Wrong credentials are never attached to one field: that would reveal
  /// which part was wrong.
  static String _messageFor(Object error) =>
      error is AppException ? error.message : ApiErrorCodes.genericMessage;
}
