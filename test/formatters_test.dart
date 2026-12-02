import 'package:chirkut/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 1, 20, 0); // a Monday evening

  group('chatListTime', () {
    test('today shows the time', () {
      expect(
        Formatters.chatListTime(DateTime(2026, 12, 1, 9, 5), now: now),
        '9:05 AM',
      );
    });

    test('yesterday is labelled', () {
      expect(
        Formatters.chatListTime(DateTime(2026, 11, 30, 23, 0), now: now),
        'Yesterday',
      );
    });

    test('earlier this week shows the weekday', () {
      // 2026-11-27 is a Friday, 3 days before.
      expect(
        Formatters.chatListTime(DateTime(2026, 11, 27, 12, 0), now: now),
        'Friday',
      );
    });

    test('older dates show day + month, other years add the year', () {
      expect(
        Formatters.chatListTime(DateTime(2026, 10, 3, 12, 0), now: now),
        '3 Oct',
      );
      expect(
        Formatters.chatListTime(DateTime(2025, 10, 3, 12, 0), now: now),
        '3 Oct 2025',
      );
    });
  });

  group('dateSeparatorLabel', () {
    test('today / yesterday / older', () {
      expect(
        Formatters.dateSeparatorLabel(DateTime(2026, 12, 1, 8), now: now),
        'Today',
      );
      expect(
        Formatters.dateSeparatorLabel(DateTime(2026, 11, 30, 8), now: now),
        'Yesterday',
      );
      expect(
        Formatters.dateSeparatorLabel(DateTime(2026, 11, 15, 8), now: now),
        '15 November',
      );
      expect(
        Formatters.dateSeparatorLabel(DateTime(2025, 11, 15, 8), now: now),
        '15 November 2025',
      );
    });
  });

  group('duration', () {
    test('formats m:ss with padded seconds', () {
      expect(Formatters.duration(const Duration(seconds: 7)), '0:07');
      expect(
        Formatters.duration(const Duration(minutes: 1, seconds: 23)),
        '1:23',
      );
      expect(Formatters.durationMs(65000), '1:05');
    });
  });

  group('lastSeen', () {
    test('today and yesterday phrasing', () {
      expect(
        Formatters.lastSeen(DateTime(2026, 12, 1, 16, 32), now: now),
        'last seen today at 4:32 PM',
      );
      expect(
        Formatters.lastSeen(DateTime(2026, 11, 30, 16, 32), now: now),
        'last seen yesterday at 4:32 PM',
      );
    });
  });
}
