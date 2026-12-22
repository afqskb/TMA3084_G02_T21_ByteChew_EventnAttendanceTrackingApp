import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/attendance.dart';

void main() {
  late Attendance attendance;

  final notification = <String, dynamic>{
    'event': {'id': 'event001', 'title': 'Technology Workshop'},
  };

  setUp(() {
    attendance = Attendance.forTesting();
  });

  tearDown(() {
    attendance.dispose();
  });

  group('Notification Tests', () {
    test('Valid general notification is visible', () {
      expect(
        attendance.shouldShowNotification('general001', notification),
        isTrue,
      );
    });

    test('Organiser notification remains visible', () {
      expect(
        attendance.shouldShowNotification('org_event001', notification),
        isTrue,
      );
    });

    test('Cancellation notification remains visible', () {
      expect(
        attendance.shouldShowNotification('cancel_event001', notification),
        isTrue,
      );
    });

    test('Notification without event information is hidden', () {
      expect(attendance.shouldShowNotification('notification001', {}), isFalse);
    });

    test('Notification without event ID is hidden', () {
      expect(
        attendance.shouldShowNotification('notification001', {
          'event': {'title': 'Workshop'},
        }),
        isFalse,
      );
    });

    test('Reminder for unbooked event is hidden', () {
      expect(
        attendance.shouldShowNotification(
          'fr17_reminder_event001',
          notification,
        ),
        isFalse,
      );
    });

    test('Update for unbooked event is hidden', () {
      expect(
        attendance.shouldShowNotification('change_event001', notification),
        isFalse,
      );
    });
  });
}
