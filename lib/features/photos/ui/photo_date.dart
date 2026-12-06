import 'package:material_ui/material_ui.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// [time] in local time as "Jan 5, 2026 5:13 PM" (m1-design §3.3); the time
/// follows the device's 12- or 24-hour setting.
String photoDateTime(
  DateTime time,
  MaterialLocalizations localizations, {
  bool alwaysUse24HourFormat = false,
}) {
  final t = time.toLocal();
  final clock = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(t),
    alwaysUse24HourFormat: alwaysUse24HourFormat,
  );
  return '${_months[t.month - 1]} ${t.day}, ${t.year} $clock';
}
