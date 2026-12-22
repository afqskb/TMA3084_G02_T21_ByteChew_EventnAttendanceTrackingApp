import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/attendance.dart';

void main() {
  late Attendance attendance;

  final publicEvent = {'visibility': 'public'};

  final universityEvent = {'visibility': 'university'};

  setUp(() {
    attendance = Attendance.forTesting();
  });

  tearDown(() {
    attendance.dispose();
  });

  group('Role Permission Tests', () {
    test('Public user can join public event', () {
      expect(attendance.isAudienceAllowed(publicEvent, 'public'), isTrue);
    });

    test('Public user cannot join university event', () {
      expect(attendance.isAudienceAllowed(universityEvent, 'public'), isFalse);
    });

    test('Student can join public event', () {
      expect(attendance.isAudienceAllowed(publicEvent, 'student'), isTrue);
    });

    test('Student can join university event', () {
      expect(attendance.isAudienceAllowed(universityEvent, 'student'), isTrue);
    });

    test('Organiser can join university event', () {
      expect(
        attendance.isAudienceAllowed(universityEvent, 'organizer'),
        isTrue,
      );
    });

    test('Admin can join public event', () {
      expect(attendance.isAudienceAllowed(publicEvent, 'admin'), isTrue);
    });

    test('Staff can join university event', () {
      expect(attendance.isAudienceAllowed(universityEvent, 'staff'), isTrue);
    });

    test('Unknown role cannot join public event', () {
      expect(attendance.isAudienceAllowed(publicEvent, 'unknown'), isFalse);
    });

    test('Role comparison ignores case and spaces', () {
      expect(
        attendance.isAudienceAllowed(universityEvent, ' STUDENT '),
        isTrue,
      );
    });

    test('Unknown event visibility prevents attendance', () {
      expect(
        attendance.isAudienceAllowed({'visibility': 'invalid'}, 'student'),
        isFalse,
      );
    });
  });
}
