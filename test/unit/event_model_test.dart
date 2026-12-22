import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/models/app_user.dart';
import 'package:event_tracking_app/services/attendance.dart';

void main() {
  group('Application Data Model Tests', () {
    test('AppUser stores the correct user ID', () {
      final user = AppUser(uid: 'student123');

      expect(user.uid, 'student123');
    });

    test('Event notification stores the correct information', () {
      final timestamp = DateTime(2026, 12, 22);

      final notification = EventNotificationItem(
        id: 'notification001',
        event: {'id': 'event001', 'title': 'Technology Workshop'},
        message: 'Event details updated',
        isUpdateAlert: true,
        timestamp: timestamp,
      );

      expect(notification.id, 'notification001');
      expect(notification.event['id'], 'event001');
      expect(notification.event['title'], 'Technology Workshop');
      expect(notification.message, 'Event details updated');
      expect(notification.isUpdateAlert, isTrue);
      expect(notification.timestamp, timestamp);
      expect(notification.forOrganiser, isFalse);
    });

    test('Organiser notification retains organiser flag', () {
      final notification = EventNotificationItem(
        id: 'notification002',
        event: {'id': 'event002', 'title': 'Sports Tournament'},
        message: 'Event notification',
        isUpdateAlert: false,
        timestamp: DateTime(2026, 12, 22),
        forOrganiser: true,
      );

      expect(notification.forOrganiser, isTrue);
      expect(notification.isUpdateAlert, isFalse);
    });
  });
}
