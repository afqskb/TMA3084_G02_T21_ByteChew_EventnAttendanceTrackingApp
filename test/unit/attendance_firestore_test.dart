import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:event_tracking_app/services/attendance.dart';
import 'package:event_tracking_app/services/local_notification_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends Fake implements User {
  _User(this.uid);

  @override
  final String uid;
}

class _Auth extends Fake implements FirebaseAuth {
  final _changes = StreamController<User?>.broadcast();

  @override
  User? currentUser;

  @override
  Stream<User?> authStateChanges() => _changes.stream;

  void changeUser(String? uid) {
    currentUser = uid == null ? null : _User(uid);
    _changes.add(currentUser);
  }

  Future<void> close() => _changes.close();
}

class _Reminders extends Fake implements LocalNotificationService {
  bool enabled = true;
  final scheduled = <String, DateTime>{};
  final cancelled = <String>[];
  final accountCleanups = <String?>[];
  final changes = <String, bool>{};
  final desired = <Set<String>>[];

  @override
  Future<bool> remindersEnabled() async => enabled;

  @override
  Future<void> cancelOtherAccounts(String? uid) async {
    accountCleanups.add(uid);
  }

  @override
  Future<void> cancelUndesiredReminders(String uid, Set<String> desired) async {
    this.desired.add(Set.of(desired));
  }

  @override
  Future<void> cancelReminder(String eventId) async {
    cancelled.add(eventId);
    scheduled.remove(eventId);
  }

  @override
  Future<void> scheduleSevenDayReminder({
    required String eventId,
    required String eventTitle,
    required DateTime eventDate,
  }) async {
    scheduled[eventId] = eventDate;
  }

  @override
  Future<void> showEventChangeAlert({
    required String uid,
    required String notificationId,
    required String eventId,
    required String eventTitle,
    required String message,
    required bool isCancelled,
  }) async {
    changes[notificationId] = isCancelled;
  }
}

// Wait for Firestore snapshot listeners and the real service's async work.
Future<void> _waitFor(FutureOr<bool> Function() condition) async {
  final timer = Stopwatch()..start();
  while (!await condition()) {
    if (timer.elapsed > const Duration(seconds: 8)) {
      fail('Timed out waiting for attendance state or notification history.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const uid = 'student-a';
  late FakeFirebaseFirestore firestore;
  late _Auth auth;
  late _Reminders reminders;
  late Attendance attendance;
  late SharedPreferences prefs;
  late DateTime now;
  var started = false;

  CollectionReference<Map<String, dynamic>> bookings(String account) =>
      firestore.collection('byteChew').doc(account).collection('eventBookings');

  CollectionReference<Map<String, dynamic>> notifications(String account) =>
      firestore.collection('byteChew').doc(account).collection('notifications');

  Map<String, dynamic> event(
    String title, {
    String status = 'published',
    String visibility = 'public',
    DateTime? date,
    String? owner,
  }) => {
    'title': title,
    'status': status,
    'visibility': visibility,
    'date': Timestamp.fromDate(date ?? now.add(const Duration(days: 14))),
    'time': '10:00 AM',
    'locationName': 'Main Hall',
    'category': 'Technology',
    'registrationOpen': true,
    'attendeeCount': 1,
    'capacity': 20,
    'organiserId': ?owner,
  };

  Future<void> putEvent(String id, Map<String, dynamic> data) =>
      firestore.collection('events').doc(id).set(data);

  Future<void> putBooking(String id, {DateTime? bookedAt}) => bookings(uid)
      .doc(id)
      .set({
        'eventId': id,
        'bookedAt': Timestamp.fromDate(
          bookedAt ?? now.subtract(const Duration(days: 30)),
        ),
      });

  Set<String> visibleIds() => attendance.remoteEvents
      .map((event) => (event as Map)['id'].toString())
      .toSet();

  Future<void> start({String role = 'student'}) async {
    await firestore.collection('byteChew').doc(uid).set({'role': role});
    attendance = Attendance.withServices(
      auth: auth,
      firestore: firestore,
      notifications: reminders,
    );
    started = true;
    auth.changeUser(uid);
    await _waitFor(() => attendance.streamsReady);
    await attendance.waitForPendingWork();
  }

  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await attendance.waitForPendingWork();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> history() async =>
      (await notifications(uid).get()).docs;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    firestore = FakeFirebaseFirestore();
    auth = _Auth();
    reminders = _Reminders();
    now = DateTime.now();
    started = false;
  });

  tearDown(() async {
    if (started) {
      await settle();
      attendance.dispose();
    }
    await auth.close();
    debugDefaultTargetPlatformOverride = null;
  });

  group('Attendance Firestore listeners and reminder logic', () {
    test(
      'Public and student roles receive only permitted published events',
      () async {
        await putEvent('public', event('Public event'));
        await putEvent(
          'student',
          event('Student event', visibility: 'university'),
        );
        await putEvent('draft', event('Draft event', status: 'draft'));
        await putEvent('closed', event('Closed event', status: 'closed'));
        await putEvent('flagged', {
          ...event('Cancelled event'),
          'cancelled': true,
        });

        await start(role: 'public');
        expect(visibleIds(), {'public'});

        await firestore.collection('byteChew').doc(uid).update({
          'role': 'student',
        });
        await _waitFor(() => visibleIds().contains('student'));
        expect(visibleIds(), {'public', 'student'});
      },
    );

    test(
      'Confirmed booking loads, schedules reminder and updates on deletion',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();

        await _waitFor(() => reminders.scheduled.containsKey('${uid}_event1'));

        final data = attendance.current({'id': 'event1', 'remote': true});
        expect(attendance.booked(data), isTrue);
        expect(attendance.events, hasLength(1));
        expect(attendance.count(data), 1);
        expect(reminders.scheduled, hasLength(1));

        await bookings(uid).doc('event1').delete();
        await _waitFor(() => attendance.events.isEmpty);
        await _waitFor(() => !reminders.scheduled.containsKey('${uid}_event1'));
        expect(attendance.booked(data), isFalse);
        expect(reminders.cancelled, contains('${uid}_event1'));
      },
    );

    test(
      'Turning reminder preference off cancels scheduled reminder',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();
        await _waitFor(() => reminders.scheduled.containsKey('${uid}_event1'));

        reminders.enabled = false;
        attendance.refreshReminderPreferences();
        await _waitFor(() => reminders.scheduled.isEmpty);
        expect(reminders.desired.last, isEmpty);
        expect(reminders.cancelled, contains('${uid}_event1'));
      },
    );

    test(
      'Existing reminder history keeps the countdown scheduled',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await notifications(uid).doc('fr17_reminder_event1').set({
          'event': {'id': 'event1'},
          'eventId': 'event1',
          'timestamp': Timestamp.fromDate(now),
        });

        await start();
        await _waitFor(() => reminders.scheduled.containsKey('${uid}_event1'));
        expect(await history(), hasLength(1));
      },
    );

    test('Late-booked event schedules reminders and saves history', () async {
      await putEvent(
        'late',
        event('Late-booked event', date: now.add(const Duration(days: 3))),
      );
      await putBooking('late', bookedAt: now);
      await start();

      await _waitFor(() => reminders.scheduled.containsKey('${uid}_late'));
      final ref = notifications(uid).doc('fr17_reminder_late');
      await _waitFor(() async => (await ref.get()).exists);
      expect(await history(), hasLength(1));
    });

    test('Past or undated events do not schedule reminders', () async {
      await putEvent(
        'past',
        event('Past event', date: now.subtract(const Duration(days: 1))),
      );
      await putEvent('undated', {
        ...event('Undated event'),
        'date': 'invalid-date',
      });
      await putEvent('noStamp', event('Missing booking timestamp'));
      await putBooking('past');
      await putBooking('undated');
      await bookings(uid).doc('noStamp').set({'eventId': 'noStamp'});

      await start();
      await settle();
      expect(attendance.events, hasLength(3));
      expect(reminders.scheduled, isEmpty);
      expect(await history(), isEmpty);
    });

    test(
      'Due reminder is stored in-app even when device reminders disabled',
      () async {
        reminders.enabled = false;
        await putEvent(
          'due',
          event('Upcoming event', date: now.add(const Duration(days: 3))),
        );
        await putBooking('due');
        await start();

        final ref = notifications(uid).doc('fr17_reminder_due');
        await _waitFor(() async => (await ref.get()).exists);
        final data = (await ref.get()).data()!;
        expect(data['eventId'], 'due');
        expect(data['isRead'], isFalse);
        expect(data['isUpdateAlert'], isFalse);
        expect(reminders.scheduled, isEmpty);

        // Repeated synchronization should not create duplicate history entries.
        attendance.refreshReminderPreferences();
        await settle();
        expect(await history(), hasLength(1));

        expect(
          await attendance.markNotificationRead('fr17_reminder_due'),
          isTrue,
        );
        expect((await ref.get()).data()?['isRead'], isTrue);
        final snapshot = await attendance.notificationsStream.first;
        expect(
          snapshot.docs.map((doc) => doc.id),
          contains('fr17_reminder_due'),
        );
      },
    );

    test(
      'Changed booked event date, time and venue generate attendee alert',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();

        const key = 'fr18_snapshot_student-a_event1';
        await _waitFor(() => prefs.getString(key) != null);

        await firestore.collection('events').doc('event1').update({
          'date': Timestamp.fromDate(now.add(const Duration(days: 16))),
          'time': '2:00 PM',
          'locationName': 'New Hall',
          'updatedAt': Timestamp.fromDate(now),
        });

        await _waitFor(
          () async =>
              (await history()).any((doc) => doc.id.startsWith('change_')),
        );
        final doc = (await history()).singleWhere(
          (doc) => doc.id.startsWith('change_'),
        );
        final data = doc.data();
        expect(data['eventId'], 'event1');
        expect(data['message'], contains('date has been changed'));
        expect(data['message'], contains('2:00 PM'));
        expect(data['message'], contains('New Hall'));
        await _waitFor(() => reminders.changes.containsKey(doc.id));
        expect(reminders.changes[doc.id], isFalse);

        // An unrelated update must not duplicate a date/time/venue alert.
        await firestore.collection('events').doc('event1').update({
          'description': 'Description only',
        });
        await settle();
        expect(
          (await history()).where((doc) => doc.id.startsWith('change_')),
          hasLength(1),
        );
      },
    );

    test(
      'Invalid persisted event snapshot is replaced with valid data',
      () async {
        const key = 'fr18_snapshot_student-a_event1';
        await prefs.setString(key, 'invalid JSON');
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();

        await _waitFor(() => prefs.getString(key) != 'invalid JSON');
        final snapshot = jsonDecode(prefs.getString(key)!) as Map;
        expect(snapshot['venue'], 'Main Hall');
        expect(await history(), isEmpty);
      },
    );

    test(
      'Organiser receives history when their published event is revised',
      () async {
        await putEvent('owned', event('Owned event', owner: uid));
        await start(role: 'organiser');

        await firestore.collection('events').doc('owned').update({
          'locationName': 'New Venue',
          'time': '3:00 PM',
          'updatedAt': Timestamp.fromDate(now),
        });

        await _waitFor(() => attendance.organiserChangeAlerts.isNotEmpty);
        final alert =
            attendance.organiserChangeAlerts.first as EventNotificationItem;
        expect(alert.forOrganiser, isTrue);
        expect(alert.message, contains('New Venue'));
        expect(alert.message, contains('3:00 PM'));
        await _waitFor(
          () async => (await notifications(uid).doc(alert.id).get()).exists,
        );
        expect(
          attendance.shouldShowNotification(alert.id, {'event': alert.event}),
          isTrue,
        );
      },
    );

    test(
      'Cancelled booked event is removed and cancellation history retained',
      () async {
        await putEvent('cancelled', event('Workshop'));
        await putBooking('cancelled');
        await start();
        await _waitFor(
          () => reminders.scheduled.containsKey('${uid}_cancelled'),
        );

        await firestore.collection('events').doc('cancelled').update({
          'status': 'cancelled',
          'cancelled': true,
        });

        final ref = notifications(uid).doc('cancel_cancelled');
        await _waitFor(() async => (await ref.get()).exists);
        await _waitFor(() => !visibleIds().contains('cancelled'));
        await _waitFor(() => reminders.changes['cancel_cancelled'] == true);
        expect(attendance.bookingAlerts, hasLength(1));
        expect(attendance.current({'id': 'cancelled'})['status'], 'cancelled');
        expect(reminders.cancelled, contains('${uid}_cancelled'));
        expect((await ref.get()).data()?['message'], contains('cancelled'));
        expect(
          attendance.shouldShowNotification(
            'cancel_cancelled',
            (await ref.get()).data()!,
          ),
          isTrue,
        );
      },
    );

    test(
      'Remote booking transaction creates booking and increases count',
      () async {
        await putEvent('event1', event('Workshop'));
        await start();

        await attendance.commitRemoteBookingForTesting(
          id: 'event1',
          cancel: false,
          role: 'student',
        );

        final booking = await bookings(uid).doc('event1').get();
        expect(booking.exists, isTrue);
        expect(booking.data()?['eventId'], 'event1');
        expect(booking.data()?['bookedAt'], isA<Timestamp>());
        expect(
          (await firestore.collection('events').doc('event1').get())
              .data()?['attendeeCount'],
          2,
        );

        await _waitFor(
          () => attendance.booked({'id': 'event1', 'remote': true}),
        );
      },
    );

    test(
      'Remote booking cancellation removes booking and decreases count',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();

        await attendance.commitRemoteBookingForTesting(
          id: 'event1',
          cancel: true,
          role: 'student',
        );

        expect((await bookings(uid).doc('event1').get()).exists, isFalse);
        expect(
          (await firestore.collection('events').doc('event1').get())
              .data()?['attendeeCount'],
          0,
        );
        await _waitFor(() => attendance.events.isEmpty);
      },
    );

    test(
      'Duplicate remote booking is rejected without changing count',
      () async {
        await putEvent('event1', event('Workshop'));
        await putBooking('event1');
        await start();

        await expectLater(
          attendance.commitRemoteBookingForTesting(
            id: 'event1',
            cancel: false,
            role: 'student',
          ),
          throwsStateError,
        );
        expect((await bookings(uid).doc('event1').get()).exists, isTrue);
        expect(
          (await firestore.collection('events').doc('event1').get())
              .data()?['attendeeCount'],
          1,
        );
      },
    );

    test(
      'Invalid count or capacity cannot be modified by transaction',
      () async {
        await putEvent('invalid', {...event('Invalid'), 'capacity': 0});
        await start();

        await expectLater(
          attendance.commitRemoteBookingForTesting(
            id: 'invalid',
            cancel: false,
            role: 'student',
          ),
          throwsStateError,
        );
        expect((await bookings(uid).doc('invalid').get()).exists, isFalse);
      },
    );

    test(
      'Remote transaction rejects closed, full or ineligible events',
      () async {
        await putEvent('closed', event('Closed', status: 'closed'));
        await putEvent('full', {...event('Full'), 'attendeeCount': 20});
        await putEvent('registration', {
          ...event('Registration closed'),
          'registrationOpen': false,
        });
        await putEvent(
          'student',
          event('Student only', visibility: 'university'),
        );
        await putEvent('ended', {
          ...event('Ended'),
          'endDate': Timestamp.fromDate(now.subtract(const Duration(days: 1))),
        });
        await start();

        for (final id in [
          'closed',
          'full',
          'registration',
          'student',
          'ended',
        ]) {
          await expectLater(
            attendance.commitRemoteBookingForTesting(
              id: id,
              cancel: false,
              role: 'public',
            ),
            throwsStateError,
          );
          expect((await bookings(uid).doc(id).get()).exists, isFalse);
        }
      },
    );

    test(
      'Missing visibility defaults to public during valid remote booking',
      () async {
        final data = event('Legacy public event')..remove('visibility');
        await putEvent('legacy', data);
        await start();

        await attendance.commitRemoteBookingForTesting(
          id: 'legacy',
          cancel: false,
          role: 'public',
        );
        expect((await bookings(uid).doc('legacy').get()).exists, isTrue);
      },
    );

    test('Account sign-out clears event and booking state', () async {
      await putEvent('event1', event('Workshop'));
      await putBooking('event1');
      await start();
      expect(attendance.events, hasLength(1));

      auth.changeUser(null);
      await _waitFor(() => attendance.remoteEvents.isEmpty);
      await _waitFor(() => reminders.accountCleanups.contains(null));
      expect(attendance.events, isEmpty);
      expect(attendance.streamsReady, isFalse);
      expect(await attendance.markNotificationRead('missing'), isFalse);
      expect(await attendance.notificationsStream.isEmpty, isTrue);
    });
  });
}