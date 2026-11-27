import 'dates.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// [weekday] follows DateTime.weekday: 1 = Monday ... 7 = Sunday.
String weekdayShort(int weekday) => _weekdays[weekday - 1];

String formatDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Turns hours-since-midnight (e.g. 7.5) into "07:30".
String formatClock(double hours) {
  final totalMinutes = (hours * 60).round();
  final h = (totalMinutes ~/ 60) % 24;
  final m = totalMinutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

String relativeDay(DateTime t, DateTime now) {
  final diff = daysBetween(t, now);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return formatDay(t);
}

String formatNumber(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

String plural(int n, String noun) => n == 1 ? '1 $noun' : '$n ${noun}s';
