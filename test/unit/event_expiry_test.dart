import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/event_expiry.dart';

void main() {
  group('Event Expiry Tests', () {
    test('Past event is expired', () {
      final event = {
        'endDate': DateTime.now().subtract(const Duration(days: 1)),
      };

      expect(hasEventEnded(event), isTrue);
    });

    test('Upcoming event is not expired', () {
      final event = {'endDate': DateTime.now().add(const Duration(days: 1))};

      expect(hasEventEnded(event), isFalse);
    });

    test('Missing end date is handled correctly', () {
      expect(hasEventEnded({}), isFalse);
    });

    test('Valid date string is parsed correctly', () {
      expect(
        parseEventDate('2026-12-22T10:00:00+08:00'),
        DateTime.utc(2026, 12, 22, 2),
      );
    });

    test('Invalid date string returns null', () {
      expect(parseEventDate('invalid-date'), isNull);
    });

    test('Empty date string returns null', () {
      expect(parseEventDate(''), isNull);
    });

    test('Null date is handled correctly', () {
      expect(parseEventDate(null), isNull);
    });
  });
}
