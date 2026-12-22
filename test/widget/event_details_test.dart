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
      'description': 'Learn programming skills',
      'visibility': 'public',
      'status': 'published',
      'capacity': 100,
      'attendeeCount': 20,
      'registrationOpen': true,
      'locationName': 'Faculty Hall',
      'date': '2026-12-25T09:30:00+08:00',
      'endDate': DateTime.now().add(const Duration(days: 1)),
      'remote': true,
    };
  });

  tearDown(() {
    Attendance.testInstance = null;
    attendance.dispose();
  });

  Future<void> openScreen(WidgetTester tester) async {
    attendance.remoteEvents.add(event);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.light,
        home: EventDetails(event: event),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<void> closeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  group('Event Details Tests', () {
    testWidgets('Event details display correct title and time', (tester) async {
      await openScreen(tester);

      expect(find.text('Event Details'), findsOneWidget);
      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);
      expect(find.text('25 December 2026'), findsOneWidget);
      expect(find.text('9:30 AM'), findsOneWidget);

      await closeScreen(tester);
    });

    testWidgets('Available event allows attendance confirmation', (
      tester,
    ) async {
      await openScreen(tester);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Attendance'),
      );

      expect(button.onPressed, isNotNull);

      await closeScreen(tester);
    });

    testWidgets('Full event disables attendance confirmation', (tester) async {
      event['attendeeCount'] = 100;

      await openScreen(tester);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Attendance'),
      );

      expect(button.onPressed, isNull);

      await closeScreen(tester);
    });

    testWidgets('Cancelled event prevents attendance', (tester) async {
      event['status'] = 'cancelled';

      await openScreen(tester);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Event Cancelled'),
      );

      expect(button.onPressed, isNull);

      await closeScreen(tester);
    });
  });
}
