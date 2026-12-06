import 'package:material_ui/material_ui.dart';

/// Quiet recency groups for Home (sentence case, DESIGN_SYSTEM.md §7).
enum RecencySection {
  today('Today'),
  yesterday('Yesterday'),
  previous7Days('Previous 7 days'),
  earlier('Earlier');

  const RecencySection(this.label);

  final String label;

  /// The group of [updatedAt] relative to [now], by local calendar day.
  static RecencySection of(DateTime updatedAt, DateTime now) {
    final days = _dayDifference(updatedAt, now);
    if (days <= 0) return today;
    if (days == 1) return yesterday;
    if (days <= 7) return previous7Days;
    return earlier;
  }
}

int _dayDifference(DateTime updatedAt, DateTime now) {
  final a = updatedAt.toLocal();
  final b = now.toLocal();
  // Calendar days, computed in UTC so a DST change cannot make it 0.96 days.
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// The muted date on a row: the time for today and yesterday (the header
/// already says the day), otherwise a short date; the year only when it is
/// not this year.
String conversationMeta(
  BuildContext context,
  DateTime updatedAt,
  DateTime now,
) {
  final local = updatedAt.toLocal();
  final l10n = MaterialLocalizations.of(context);
  switch (RecencySection.of(updatedAt, now)) {
    case RecencySection.today:
    case RecencySection.yesterday:
      return l10n.formatTimeOfDay(
        TimeOfDay.fromDateTime(local),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
    case RecencySection.previous7Days:
    case RecencySection.earlier:
      return local.year == now.toLocal().year
          ? l10n.formatShortMonthDay(local)
          : l10n.formatShortDate(local);
  }
}
