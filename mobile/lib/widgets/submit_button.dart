import 'package:material_ui/material_ui.dart';

/// Primary form button. While [loading] it is disabled (no double submit) and
/// shows a progress indicator; screen readers still hear [label].
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  static const double _indicatorSize = 20;

  final String label;
  final bool loading;

  /// `null` disables the button (e.g. during a throttle wait).
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? Semantics(
              label: label,
              child: const SizedBox.square(
                dimension: _indicatorSize,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Text(label),
    );
  }
}
