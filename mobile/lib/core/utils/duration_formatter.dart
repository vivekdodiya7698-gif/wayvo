/// Formats travel durations and timestamps in full human-readable hours & minutes.
abstract final class DurationFormatter {
  /// Formats [totalMinutes] as e.g. `2 Hours 30 Minutes`, `1 Hour 15 Minutes`,
  /// `1 Hour`, or `45 Minutes` (never decimal hours).
  static String formatHoursMinutes(int totalMinutes) {
    final safe = totalMinutes < 0 ? 0 : totalMinutes;
    final hrs = safe ~/ 60;
    final mins = safe % 60;

    final hrWord = hrs == 1 ? 'Hour' : 'Hours';
    final minWord = mins == 1 ? 'Minute' : 'Minutes';

    if (hrs == 0) {
      return '$mins $minWord';
    }
    if (mins == 0) {
      return '$hrs $hrWord';
    }
    return '$hrs $hrWord $mins $minWord';
  }

  /// Formats a [DateTime] in local time as e.g. `12:15 PM`.
  static String formatLocalTime(DateTime dt) {
    final local = dt.toLocal();
    final hour24 = local.hour;
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    final min = local.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $period';
  }

  /// Formats a [DateTime] with local date & time, e.g. `22 Dec 2026, 12:15 PM`.
  static String formatLocalDateTime(DateTime dt) {
    final local = dt.toLocal();
    const months = [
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
    final mon = months[local.month - 1];
    final day = local.day.toString().padLeft(2, '0');
    return '$day $mon ${local.year}, ${formatLocalTime(local)}';
  }
}
