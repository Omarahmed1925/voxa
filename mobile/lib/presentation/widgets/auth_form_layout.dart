import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// Shared frame of the Login and Register forms: centred, scrollable, width
/// capped on large screens, and one autofill group for password managers.
class AuthFormLayout extends StatelessWidget {
  const AuthFormLayout({
    super.key,
    required this.formKey,
    required this.autovalidateMode,
    required this.children,
  });

  final GlobalKey<FormState> formKey;
  final AutovalidateMode autovalidateMode;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.formMaxWidth,
              ),
              child: AutofillGroup(
                child: Form(
                  key: formKey,
                  autovalidateMode: autovalidateMode,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
