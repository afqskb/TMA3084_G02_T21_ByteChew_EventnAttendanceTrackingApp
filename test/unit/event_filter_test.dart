import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/home/home.dart';
import 'package:event_tracking_app/services/attendance.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

void main() {
  late Attendance attendance;

  setUp(() {
    attendance = Attendance.forTesting();
    Attendance.testInstance = attendance;

    attendance.remoteEvents.addAll([
      {
        'id': 'event001',
        'title': 'Technology Workshop',
        'category': 'Technology',
        'visibility': 'public',
        'status': 'published',
        'date': '2026-12-25T09:30:00+08:00',
        'endDate': DateTime.now().add(const Duration(days: 1)),
        'capacity': 100,
        'attendeeCount': 20,
        'remote': true,
      },
      {
        'id': 'event002',
        'title': 'Sports Tournament',
        'category': 'Sports',
        'visibility': 'university',
        'status': 'published',
        'date': '2026-12-26T09:30:00+08:00',
        'endDate': DateTime.now().add(const Duration(days: 2)),
        'capacity': 50,
        'attendeeCount': 10,
        'remote': true,
      },
    ]);
  });

  tearDown(() {
    Attendance.testInstance = null;
    attendance.dispose();
  });

  Future<void> openHome(WidgetTester tester, {String role = 'student'}) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1200));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.light,
        home: Home.forTesting(role: role),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<void> closeHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
  }

  group('Event Filtering Tests', () {
    testWidgets('Student sees public and university events', (tester) async {
      await openHome(tester);

      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);

      expect(find.text('SPORTS TOURNAMENT'), findsOneWidget);

      await closeHome(tester);
    });

    testWidgets('Public user sees only public events', (tester) async {
      await openHome(tester, role: 'public');

      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);

      expect(find.text('SPORTS TOURNAMENT'), findsNothing);

      await closeHome(tester);
    });

    testWidgets('Technology category filters the event list', (tester) async {
      await openHome(tester);

      await tester.tap(find.text('Technology'));
      await tester.pumpAndSettle();

      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);

      expect(find.text('SPORTS TOURNAMENT'), findsNothing);

      await closeHome(tester);
    });

    testWidgets('All Events restores the complete event list', (tester) async {
      await openHome(tester);

      await tester.tap(find.text('Technology'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('All Events'));
      await tester.pumpAndSettle();

      expect(find.text('TECHNOLOGY WORKSHOP'), findsOneWidget);

      expect(find.text('SPORTS TOURNAMENT'), findsOneWidget);

      await closeHome(tester);
    });
  });
}
