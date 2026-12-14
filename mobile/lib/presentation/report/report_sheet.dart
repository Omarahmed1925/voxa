import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/form_error_banner.dart';

/// The report flow (spec 010 AC5): the reason sheet, then a toast. Returns
/// `true` once the server has the report (new or earlier), so the caller hides
/// the item; `false` when the user closed the sheet.
Future<bool> reportContent(BuildContext context, ReportTarget target) async {
  final outcome = await showModalBottomSheet<ReportOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ReportSheet(target: target),
  );
  if (outcome == null || !context.mounted) return false;
  AppToast.success(
    context,
    outcome.alreadyReported
        ? ReportSheet.alreadyReported
        : ReportSheet.thanks(target),
  );
  return true;
}

/// Why the user reports an AI reply or image: one reason (required), an
/// optional note, "Send report". A failure stays in the sheet with "Try again".
class ReportSheet extends ConsumerStatefulWidget {
  const ReportSheet({super.key, required this.target});

  final ReportTarget target;

  static String title(ReportTarget target) => 'Report this ${_noun(target)}';
  static String explanation(ReportTarget target) =>
      'The ${_noun(target)} will be hidden for you, and Voxa reviews every '
      'report.';
  static const String reasonsLabel = 'What’s wrong?';
  static const String noteLabel = 'Add details (optional)';
  static const String send = 'Send report';
  static const String tryAgain = 'Try again';
  static const String failed =
      'Couldn’t send the report. Check your connection and try again.';
  static const String tooMany =
      'You’ve sent a lot of reports. Try again in a while.';
  static const String gone = 'This item no longer exists.';
  static const String invalid =
      'The note is too long or has characters that can’t be sent. Shorten it '
      'and try again.';
  static const String alreadyReported =
      'You reported this before. It stays hidden for you.';
  static String thanks(ReportTarget target) =>
      'Thanks for reporting. The ${_noun(target)} is hidden for you.';

  /// The longest note the server keeps.
  static const int noteMaxLength = 500;

  static String _noun(ReportTarget target) => switch (target) {
    ReportedMessage(isImage: false) => 'reply',
    _ => 'image',
  };

  @override
  ConsumerState<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<ReportSheet> {
  final _note = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final outcome = await ref
          .read(reportContentUseCaseProvider)
          .invoke(widget.target, reason, note: _note.text);
      if (mounted) Navigator.of(context).pop(outcome);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _message(e);
      });
    }
  }

  static String _message(AppException e) {
    final code = e is ServerException ? e.code : null;
    return switch (code) {
      ApiErrorCodes.rateLimited => ReportSheet.tooMany,
      ApiErrorCodes.messageNotFound ||
      ApiErrorCodes.imageNotFound => ReportSheet.gone,
      // A 400 is about the note, never the connection (round-2 code review).
      ApiErrorCodes.validationError => ReportSheet.invalid,
      _ => ReportSheet.failed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = widget.target;
    return Padding(
      // Above the keyboard while the note is edited.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        // Clear of the gesture bar (visual self-check): the system inset
        // under the sheet adds to the bottom margin.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.lg + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                ReportSheet.title(target),
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              ReportSheet.explanation(target),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                ReportSheet.reasonsLabel,
                style: theme.textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (value) {
                if (_sending) return;
                setState(() => _reason = value);
              },
              child: Column(
                children: [
                  for (final reason in ReportReason.values)
                    RadioListTile<ReportReason>(
                      value: reason,
                      enabled: !_sending,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        reason.label,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _note,
              enabled: !_sending,
              minLines: 1,
              maxLines: 4,
              // Counted in code points, as the server does (@CodePointLength):
              // an emoji made of several code points counts as several.
              maxLength: ReportSheet.noteMaxLength,
              maxLengthEnforcement: MaxLengthEnforcement.none,
              inputFormatters: const [
                CodePointLimitFormatter(ReportSheet.noteMaxLength),
              ],
              buildCounter:
                  (
                    context, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) {
                    final used = _note.text.runes.length;
                    return Semantics(
                      liveRegion: isFocused,
                      label:
                          '${ReportSheet.noteMaxLength - used} characters '
                          'remaining',
                      child: ExcludeSemantics(
                        child: Text('$used/${ReportSheet.noteMaxLength}'),
                      ),
                    );
                  },
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: ReportSheet.noteLabel,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_error case final error?) ...[
              FormErrorBanner(message: error),
              const SizedBox(height: AppSpacing.md),
            ],
            AppButton.primary(
              label: _error == null ? ReportSheet.send : ReportSheet.tryAgain,
              icon: Icons.outlined_flag,
              loading: _sending,
              onPressed: _reason == null ? null : () => unawaited(_send()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps a text at most [max] Unicode code points (the server's
/// `@CodePointLength` rule); an edit that would go over is refused whole.
class CodePointLimitFormatter extends TextInputFormatter {
  const CodePointLimitFormatter(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= max) return newValue;
    // An edit (typing or a paste) that would go over is refused: the old
    // text stays. Only a text that was already too long is cut.
    if (oldValue.text.runes.length <= max) return oldValue;
    final kept = String.fromCharCodes(newValue.text.runes.take(max));
    return TextEditingValue(
      text: kept,
      selection: TextSelection.collapsed(offset: kept.length),
    );
  }
}
