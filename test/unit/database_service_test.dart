import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_tracking_app/services/database.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late DatabaseService service;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    service = DatabaseService(uid: 'student-a', firestore: firestore);
  });

  test('Missing user profile returns null', () async {
    expect(await service.getUserData(), isNull);
  });

  test('Create university profile with role, name and email', () async {
    await service.createUserData('student', 'Student A', 'a@siswa.unimas.my');
    final data = await service.getUserData();
    expect(data?['role'], 'student');
    expect(data?['name'], 'Student A');
    expect(data?['email'], 'a@siswa.unimas.my');
    expect(data?['createdAt'], isA<Timestamp>());
  });

  test('Creating an existing profile does not overwrite it', () async {
    await service.createUserData('organiser', 'Original', 'a@siswa.unimas.my');
    await service.createUserData('student', 'Changed', 'other@siswa.unimas.my');

    final data = await service.getUserData();
    expect(data?['role'], 'organiser');
    expect(data?['name'], 'Original');
    expect(data?['email'], 'a@siswa.unimas.my');
  });

  test('Updating profile merges data and preserves saved interests', () async {
    await firestore.collection('byteChew').doc('student-a').set({
      'email': 'a@siswa.unimas.my',
      'interests': ['Technology'],
    });
    await service.updateUserData('student', 'New Name');
    final data = await service.getUserData();

    expect(data?['role'], 'student');
    expect(data?['name'], 'New Name');
    expect(data?['email'], 'a@siswa.unimas.my');
    expect(data?['interests'], ['Technology']);
    expect(data?['updatedAt'], isA<Timestamp>());
  });

  test('Public profile update creates a missing document', () async {
    await service.updateUserData('public', 'Visitor');
    expect((await service.getUserData())?['role'], 'public');
    expect((await service.getUserData())?['name'], 'Visitor');
  });

  test('Public profile stores role, name, email and creation time', () async {
    await service.createUserData('public', 'Visitor', 'visitor@example.com');
    final data = await service.getUserData();

    expect(data?['role'], 'public');
    expect(data?['name'], 'Visitor');
    expect(data?['email'], 'visitor@example.com');
    expect(data?['createdAt'], isA<Timestamp>());
  });

  test('Completing a profile adds a missing email and keeps the role', () async {
    await firestore.collection('byteChew').doc('student-a').set({
      'role': 'public',
      'name': 'Visitor',
      'interests': ['Sport'],
    });
    final existing = (await service.getUserData())!;

    await service.completeUserData(
      email: 'visitor@example.com',
      name: 'Other Name',
      existing: existing,
    );

    final data = await service.getUserData();
    expect(data?['email'], 'visitor@example.com');
    expect(data?['name'], 'Visitor');
    expect(data?['role'], 'public');
    expect(data?['interests'], ['Sport']);
  });

  test('Deleting one profile leaves other accounts intact', () async {
    final other = DatabaseService(uid: 'student-b', firestore: firestore);
    await service.updateUserData('student', 'A');
    await other.updateUserData('student', 'B');

    await service.deleteUserData();

    expect(await service.getUserData(), isNull);
    expect((await other.getUserData())?['name'], 'B');
  });
}
