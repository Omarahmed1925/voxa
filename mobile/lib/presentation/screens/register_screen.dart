import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/auth_validators.dart';
import 'package:voxa/presentation/providers/register_view_model.dart';
import 'package:voxa/presentation/widgets/auth_form_layout.dart';
import 'package:voxa/presentation/widgets/form_error_banner.dart';
import 'package:voxa/presentation/widgets/password_field.dart';
import 'package:voxa/presentation/widgets/submit_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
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
      if (_isEmailTaken(next.error)) {
        _takenEmail = _emailController.text.trim();
        _formKey.currentState?.validate();
      }
    });
    final state = ref.watch(registerViewModelProvider);
    final loading = state.isLoading;
    final error = loading ? null : state.error;
    final textTheme = Theme.of(context).textTheme;

    return AuthFormLayout(
      formKey: _formKey,
      autovalidateMode: _autovalidateMode,
      children: [
        Text(
          'Create your account',
          style: textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.section),
        // EMAIL_TAKEN is shown on the Email field instead.
        if (error != null && !_isEmailTaken(error)) ...[
          FormErrorBanner(
            message: error is AppException
                ? error.message
                : ApiErrorCodes.genericMessage,
          ),
          const SizedBox(height: AppSpacing.item),
        ],
        TextFormField(
          controller: _nameController,
          enabled: !loading,
          decoration: const InputDecoration(labelText: 'Name'),
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          validator: AuthValidators.displayName,
        ),
        const SizedBox(height: AppSpacing.item),
        TextFormField(
          controller: _emailController,
          enabled: !loading,
          decoration: const InputDecoration(labelText: 'Email'),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          validator: _validateEmail,
        ),
        const SizedBox(height: AppSpacing.item),
        PasswordField(
          controller: _passwordController,
          enabled: !loading,
          validator: AuthValidators.newPassword,
          autofillHints: const [AutofillHints.newPassword],
          onFieldSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: AppSpacing.section),
        SubmitButton(
          label: 'Create account',
          loading: loading,
          onPressed: _submit,
        ),
        const SizedBox(height: AppSpacing.small),
        TextButton(
          onPressed: loading ? null : () => context.go(AppRoutes.login),
          child: const Text('Already have an account? Log in'),
        ),
      ],
    );
  }
}
