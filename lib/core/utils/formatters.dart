import 'package:intl/intl.dart';

/// Time/date formatting helpers for chat UI.
class Formatters {
  Formatters._();

  static final DateFormat _time = DateFormat('h:mm a');
  static final DateFormat _dayMonth = DateFormat('d MMM');
  static final DateFormat _dayMonthYear = DateFormat('d MMM yyyy');
  static final DateFormat _fullDate = DateFormat('d MMMM yyyy');

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Small timestamp inside a message bubble: "4:32 PM".
  static String messageTime(DateTime time) => _time.format(time);

  /// Timestamp for the chat list: time today, "Yesterday", a weekday this
  /// week, otherwise a short date.
  static String chatListTime(DateTime time, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final day = DateTime(time.year, time.month, time.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return _time.format(time);
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return DateFormat('EEEE').format(time);
    if (time.year == reference.year) return _dayMonth.format(time);
    return _dayMonthYear.format(time);
  }

  /// Label for the date separator between message groups.
  static String dateSeparatorLabel(DateTime time, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (isSameDay(time, reference)) return 'Today';
    if (isSameDay(time, reference.subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }
    if (time.year == reference.year) {
      return DateFormat('d MMMM').format(time);
    }
    return _fullDate.format(time);
  }

  /// "last seen today at 4:32 PM" / "last seen yesterday at …" /
  /// "last seen 3 Dec at …".
  static String lastSeen(DateTime time, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (isSameDay(time, reference)) {
      return 'last seen today at ${_time.format(time)}';
    }
    if (isSameDay(time, reference.subtract(const Duration(days: 1)))) {
      return 'last seen yesterday at ${_time.format(time)}';
    }
    return 'last seen ${_dayMonth.format(time)} at ${_time.format(time)}';
  }

  /// Voice clip duration: "0:07", "1:23".
  static String duration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  static String durationMs(int milliseconds) =>
      duration(Duration(milliseconds: milliseconds));
}
