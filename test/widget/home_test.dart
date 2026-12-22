import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/home/home_event_cards.dart';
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
      'date': '2026-12-25T09:30:00+08:00',
      'capacity': 100,
      'attendeeCount': 20,
      'visibility': 'public',
      'status': 'published',
      'remote': true,
    };
  });

  tearDown(() {
    Attendance.testInstance = null;
    attendance.dispose();
  });

  Widget buildHome(
    List<Map<String, dynamic>> events, {
    bool dark = false,
    Future<void> Function(Map<String, dynamic>, List<Color>)? onOpen,
  }) {
    attendance.remoteEvents.addAll(events);

    return MaterialApp(
      theme: dark ? AppThemes.dark : AppThemes.light,
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return ListView(
              children: buildHomeEventCards(
                context,
                events,
                onOpen ?? (event, colors) async {},
              ),
            );
          },
        ),
      ),
    );
  }

  group('Home Event Discovery Tests', () {
    testWidgets('Empty event list in light mode', (tester) async {
      await tester.pumpWidget(buildHome([]));

      expect(find.text('No matching events found'), findsOneWidget);
    });

    testWidgets('Empty event list in dark mode', (tester) async {
      await tester.pumpWidget(buildHome([], dark: true));

      expect(find.text('No matching events found'), findsOneWidget);
    });

    testWidgets('Event card displays correct information', (tester) async {
      await tester.pumpWidget(buildHome([event]));

      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);

      expect(find.text('25.12.2026 | 9.30AM'), findsOneWidget);

      expect(find.text('20 / 100 attendees'), findsOneWidget);
    });

    testWidgets('Tapping an event passes the selected event', (tester) async {
      String? selectedId;

      await tester.pumpWidget(
        buildHome(
          [event],
          onOpen: (selectedEvent, colors) async {
            selectedId = selectedEvent['id'].toString();
          },
        ),
      );

      await tester.tap(find.text('TECHNOLOGY WORKSHOP'));
      await tester.pumpAndSettle();

      expect(selectedId, 'event001');
    });

    testWidgets('Invalid event date displays fallback text', (tester) async {
      event['date'] = 'invalid-date';

      await tester.pumpWidget(buildHome([event]));

      expect(find.text('Date to be announced'), findsOneWidget);
    });
  });
}
