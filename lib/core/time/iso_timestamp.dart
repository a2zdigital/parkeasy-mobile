/// [time] in ISO 8601 with its offset from UTC, to the second, such as
/// `2026-12-15T10:30:00+05:30`. A UTC time is written with `+00:00`.
///
/// Dart's own `toIso8601String` leaves the offset out of a local time, and
/// the API needs it to know when a photo was taken.
String isoTimestampWithOffset(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final offset = time.isUtc ? Duration.zero : time.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '${time.year.toString().padLeft(4, '0')}-${two(time.month)}-'
      '${two(time.day)}T${two(time.hour)}:${two(time.minute)}:'
      '${two(time.second)}$sign${two(minutes ~/ 60)}:${two(minutes % 60)}';
}
