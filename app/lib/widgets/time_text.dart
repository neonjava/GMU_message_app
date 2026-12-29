import 'package:flutter/material.dart';

const _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The time of day, in the 12 or 24 hour style the phone is set to.
String clockTime(BuildContext context, DateTime time) =>
    TimeOfDay.fromDateTime(time.toLocal()).format(context);

/// Calendar days between two moments. Going through UTC dates avoids being
/// off by one where a day has 23 or 25 hours.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String dayName(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final date = '${local.day} ${_months[local.month - 1]}';
  return switch (_daysBetween(local, today)) {
    <= 0 => 'Today',
    1 => 'Yesterday',
    < 7 => _days[local.weekday - 1],
    _ => local.year == today.year ? date : '$date ${local.year}',
  };
}

/// Short form for the chat list: a time today, otherwise a day.
String listTime(BuildContext context, DateTime time) {
  final day = dayName(time);
  return day == 'Today' ? clockTime(context, time) : day;
}

String lastSeen(BuildContext context, DateTime? time) {
  if (time == null) return 'Offline';
  final day = dayName(time);
  final at = clockTime(context, time);
  return switch (day) {
    'Today' => 'Last seen at $at',
    'Yesterday' => 'Last seen yesterday at $at',
    _ => 'Last seen $day',
  };
}
