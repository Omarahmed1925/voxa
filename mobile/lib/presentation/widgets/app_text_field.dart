import 'package:material_ui/material_ui.dart';

/// The app's plain text input (everything except passwords, see
/// `PasswordField`). Screens use the named constructors so the email and name
/// configuration lives in one place; the look comes from the theme's
/// `inputDecorationTheme`.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.enabled = true,
    this.keyboardType,
    this.autocorrect = true,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
  });

  /// Email: no autocorrect or capitalization. [forNewAccount] picks the
  /// autofill hints: sign-up offers to save a new username, login offers the
  /// saved one (password managers pair `username` with the password).
  const AppTextField.email({
    super.key,
    required this.controller,
    required this.validator,
    this.enabled = true,
    bool forNewAccount = false,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
  }) : label = 'Email',
       keyboardType = TextInputType.emailAddress,
       autocorrect = false,
       textCapitalization = TextCapitalization.none,
       autofillHints = forNewAccount
           ? const [AutofillHints.email, AutofillHints.newUsername]
           : const [AutofillHints.email, AutofillHints.username];

  /// Display name: words capitalized, autofilled from the user's name.
  const AppTextField.name({
    super.key,
    required this.controller,
    required this.validator,
    this.enabled = true,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
  }) : label = 'Name',
       keyboardType = TextInputType.name,
       autocorrect = false,
       textCapitalization = TextCapitalization.words,
       autofillHints = const [AutofillHints.name];

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;
  final bool enabled;
  final TextInputType? keyboardType;
  final bool autocorrect;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      decoration: InputDecoration(labelText: label),
      keyboardType: keyboardType,
      autocorrect: autocorrect,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      validator: validator,
    );
  }
}
