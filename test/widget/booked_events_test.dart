import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/event_booked/event_booked.dart';
import 'package:event_tracking_app/services/attendance.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

void main() {
  late Attendance attendance;

  final event = {
    'id': 'event001',
    'title': 'Technology Workshop',
    'locationName': 'Faculty Hall',
    'date': '2026-12-25T09:30:00+08:00',
    'endDate': DateTime.now().add(const Duration(days: 1)),
    'visibility': 'public',
    'status': 'published',
    'capacity': 100,
    'attendeeCount': 20,
    'remote': true,
  };

  Future<void> openScreen(
    WidgetTester tester, {
    List<String> bookedIds = const [],
  }) async {
    attendance = Attendance.forTesting(bookedIds: bookedIds);

    Attendance.testInstance = attendance;
    attendance.remoteEvents.add(event);

    await tester.pumpWidget(
      MaterialApp(theme: AppThemes.light, home: const EventJoined()),
    );

    await tester.pumpAndSettle();
  }

  Future<void> closeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    Attendance.testInstance = null;
    attendance.dispose();
  }

  group('Booked Events Tests', () {
    testWidgets('No bookings displays empty message', (tester) async {
      await openScreen(tester);

      expect(find.text('Booked Events'), findsOneWidget);
      expect(find.text('No booked events yet.'), findsOneWidget);

      await closeScreen(tester);
    });

    testWidgets('Confirmed booking appears in booked events', (tester) async {
      await openScreen(tester, bookedIds: ['event001']);

      expect(find.text('Technology Workshop'), findsOneWidget);

      expect(find.text('Faculty Hall'), findsOneWidget);

      expect(find.text('25.12.2026 • 9:30 AM'), findsOneWidget);

      await closeScreen(tester);
    });

    testWidgets('Unbooked event does not appear in the list', (tester) async {
      await openScreen(tester);

      expect(find.text('Technology Workshop'), findsNothing);

      await closeScreen(tester);
    });

    testWidgets('Tapping booked event opens event details', (tester) async {
      await openScreen(tester, bookedIds: ['event001']);

      await tester.tap(find.text('Technology Workshop'));
      await tester.pumpAndSettle();

      expect(find.text('Event Details'), findsOneWidget);

      expect(find.text('Cancel Attendance'), findsOneWidget);

      await closeScreen(tester);
    });
  });
}
