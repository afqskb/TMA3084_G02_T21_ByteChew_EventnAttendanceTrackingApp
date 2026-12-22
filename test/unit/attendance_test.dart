import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/attendance.dart';

void main() {
  late Attendance attendance;
  late Map<String, dynamic> event;

  setUp(() {
    attendance = Attendance.forTesting();

    event = {
      'id': 'event001',
      'title': 'Technology Workshop',
      'visibility': 'public',
      'status': 'published',
      'capacity': 100,
      'attendeeCount': 20,
      'registrationOpen': true,
      'endDate': DateTime.now().add(const Duration(days: 1)),
    };
  });

  tearDown(() {
    attendance.dispose();
  });

  group('Attendance Tests', () {
    test('Available event can be booked', () {
      expect(attendance.canBook(event), isTrue);
    });

    test('Full event cannot be booked', () {
      event['attendeeCount'] = 100;

      expect(attendance.canBook(event), isFalse);
    });

    test('Cancelled event cannot be booked', () {
      event['status'] = 'cancelled';

      expect(attendance.canBook(event), isFalse);
    });

    test('Expired event cannot be booked', () {
      event['endDate'] = DateTime.now().subtract(const Duration(days: 1));

      expect(attendance.canBook(event), isFalse);
    });

    test('Closed registration prevents booking', () {
      event['registrationOpen'] = false;

      expect(attendance.canBook(event), isFalse);
    });

    test('Correct attendee count is returned', () {
      expect(attendance.count(event), 20);
    });

    test('Attendee count stored as string is handled', () {
      event['attendeeCount'] = '20';

      expect(attendance.count(event), 20);
    });

    test('Missing attendee count defaults to zero', () {
      event.remove('attendeeCount');

      expect(attendance.count(event), 0);
    });

    test('Latest event information is returned', () {
      attendance.remoteEvents.add({
        ...event,
        'title': 'Updated Technology Workshop',
        'attendeeCount': 30,
      });

      final updated = attendance.current(event);

      expect(updated['title'], 'Updated Technology Workshop');

      expect(updated['attendeeCount'], 30);
    });

    test('Unavailable remote event cannot be booked', () {
      event['remote'] = true;

      expect(attendance.canBook(event), isFalse);
    });
  });
}
