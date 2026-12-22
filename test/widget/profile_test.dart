import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/profile/profile.dart';

void main() {
  group('Profile Role Tests', () {
    test('Student role displays correct label', () {
      expect(profileRoleLabel('student'), 'University Student');
    });

    test('Public role displays correct label', () {
      expect(profileRoleLabel('public'), 'Public User');
    });

    test('Organiser role displays correct label', () {
      expect(profileRoleLabel('organizer'), 'Organiser');
    });

    test('Admin role displays correct label', () {
      expect(profileRoleLabel('admin'), 'System Admin');
    });

    test('Staff role displays correct label', () {
      expect(profileRoleLabel('staff'), 'Staff');
    });

    test('Unknown role displays guest label', () {
      expect(profileRoleLabel('unknown'), 'Guest');
    });
  });

  group('Matric Number Tests', () {
    test('Extract matric number from student email', () {
      expect(matricFromEmail('71234@siswa.unimas.my'), '71234');
    });

    test('Student email domain is case insensitive', () {
      expect(matricFromEmail('71234@SISWA.UNIMAS.MY'), '71234');
    });

    test('Personal email does not return matric number', () {
      expect(matricFromEmail('user@gmail.com'), isNull);
    });

    test('Null email is handled correctly', () {
      expect(matricFromEmail(null), isNull);
    });

    test('Email without matric number returns null', () {
      expect(matricFromEmail('@siswa.unimas.my'), isNull);
    });
  });
}
