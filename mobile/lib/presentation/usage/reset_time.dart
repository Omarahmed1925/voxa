import 'package:material_ui/material_ui.dart';

/// "01:00" (or "1:00 AM", following the device's 24-hour setting): the local
/// time of [resetsAt] (UTC from the server).
String resetClock(BuildContext context, DateTime resetsAt) {
  final local = resetsAt.toLocal();
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

/// "in about 3 hours", "in 25 minutes", "in a moment": how long until
/// [resetsAt]. Whole words, also for screen readers.
String resetHint(DateTime resetsAt, DateTime now) {
  final left = resetsAt.difference(now);
  final minutes = left.inMinutes;
  if (minutes < 1) return 'in a moment';
  if (minutes < 60) return minutes == 1 ? 'in 1 minute' : 'in $minutes minutes';
  final hours = (minutes / 60).round();
  return hours == 1 ? 'in about 1 hour' : 'in about $hours hours';
}

/// "Resets at 01:00, in about 3 hours".
String resetsAtLine(BuildContext context, DateTime resetsAt, DateTime now) =>
    'Resets at ${resetClock(context, resetsAt)}, ${resetHint(resetsAt, now)}';
