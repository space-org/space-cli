/// Parses an ISO 8601 date-time string as UTC.
///
/// PowerSync stores all timestamps in UTC, but the sync round-trip through
/// PostgreSQL strips the `Z` suffix. Without it, [DateTime.parse] interprets
/// the string as local time, shifting it by the device's timezone offset.
DateTime parseUtcDateTime(String s) {
  final dt = DateTime.parse(s);
  return dt.isUtc
      ? dt
      : DateTime.utc(
        dt.year,
        dt.month,
        dt.day,
        dt.hour,
        dt.minute,
        dt.second,
        dt.millisecond,
        dt.microsecond,
      );
}
