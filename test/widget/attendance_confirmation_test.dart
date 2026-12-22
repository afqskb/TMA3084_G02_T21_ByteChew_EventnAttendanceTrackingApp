import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/event_details/event_details.dart';
import 'package:event_tracking_app/services/attendance.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

void main() {
  late Attendance attendance;
  late Map<String, dynamic> event;

  setUp(() {
    attendance = Attendance.forTesting();
    Attendance.testInstance = attendance;

    event = {
      'id': 'event001',
      'title': 'Technology Workshop',
      'visibility': 'public',
      'status': 'published',
      'capacity': 100,
      'attendeeCount': 20,
      'registrationOpen': true,
      'locationName': 'Faculty Hall',
      'date': '2026-12-25T09:30:00+08:00',
      'endDate': DateTime.now().add(const Duration(days: 1)),
      'remote': false,
    };
  });

  tearDown(() {
    Attendance.testInstance = null;
    attendance.dispose();
  });

  Future<void> openEvent(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.light,
        home: EventDetails(event: event),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<void> closeEvent(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  group('Attendance Confirmation Tests', () {
    testWidgets('Confirm attendance opens confirmation dialog', (tester) async {
      await openEvent(tester);

      await tester.tap(find.text('Confirm Attendance'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm attendance?'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(attendance.booked(event), isFalse);

      await closeEvent(tester);
    });

    testWidgets('Confirm attendance increases attendee count', (tester) async {
      await openEvent(tester);

      await tester.tap(find.text('Confirm Attendance'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Attendance Confirmed!'), findsOneWidget);

      expect(attendance.booked(event), isTrue);
      expect(attendance.count(event), 21);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Cancel Attendance'), findsOneWidget);

      await closeEvent(tester);
    });

    testWidgets('Cancelling attendance decreases attendee count', (
      tester,
    ) async {
      await openEvent(tester);

      await tester.tap(find.text('Confirm Attendance'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel Attendance'));
      await tester.pumpAndSettle();

      expect(find.text('Cancel attendance?'), findsOneWidget);

      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();

      expect(find.text('You have cancelled your attendance'), findsOneWidget);

      expect(attendance.booked(event), isFalse);
      expect(attendance.count(event), 20);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Attendance'), findsOneWidget);

      await closeEvent(tester);
    });
  });
}
