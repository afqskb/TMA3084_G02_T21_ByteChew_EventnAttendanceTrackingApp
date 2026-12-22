import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/campus_map/campus_map.dart';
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
      'locationName': 'Faculty Hall',
      'visibility': 'public',
      'status': 'published',
      'latitude': 1.465,
      'longitude': 110.428,
      'date': '2026-12-25T09:30:00+08:00',
      'endDate': DateTime.now().add(const Duration(days: 1)),
      'remote': true,
    };
  });

  tearDown(() {
    Attendance.testInstance = null;
    attendance.dispose();
  });

  Future<void> openMap(WidgetTester tester, {String role = 'student'}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.light,
        home: CampusMap(userRole: role, showTiles: false),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<void> closeMap(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  group('Campus Map Tests', () {
    testWidgets('Campus Map displays correctly', (tester) async {
      await openMap(tester);

      expect(find.text('Campus Map'), findsOneWidget);
      expect(find.text('0 mapped events'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Published event displays a map marker', (tester) async {
      attendance.remoteEvents.add(event);

      await openMap(tester);

      expect(find.text('1 mapped events'), findsOneWidget);
      expect(find.text('Technology Workshop'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Cancelled event is excluded from map', (tester) async {
      event['status'] = 'cancelled';
      attendance.remoteEvents.add(event);

      await openMap(tester);

      expect(find.text('0 mapped events'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Expired event is excluded from map', (tester) async {
      event['endDate'] = DateTime.now().subtract(const Duration(days: 1));

      attendance.remoteEvents.add(event);

      await openMap(tester);

      expect(find.text('0 mapped events'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Public users cannot see university-only markers', (
      tester,
    ) async {
      event['visibility'] = 'university';
      attendance.remoteEvents.add(event);

      await openMap(tester, role: 'public');

      expect(find.text('0 mapped events'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Students can see university-only markers', (tester) async {
      event['visibility'] = 'university';
      attendance.remoteEvents.add(event);

      await openMap(tester, role: 'student');

      expect(find.text('1 mapped events'), findsOneWidget);

      await closeMap(tester);
    });

    testWidgets('Invalid coordinates prevent map marker', (tester) async {
      event['latitude'] = 120;
      attendance.remoteEvents.add(event);

      await openMap(tester);

      expect(find.text('0 mapped events'), findsOneWidget);

      await closeMap(tester);
    });
  });
}
