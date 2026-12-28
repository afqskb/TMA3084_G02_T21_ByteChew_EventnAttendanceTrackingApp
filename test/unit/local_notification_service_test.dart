import 'package:event_tracking_app/services/local_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _Pending extends Fake implements PendingNotificationRequest {
  _Pending(this.id, this.payload);

  @override
  final int id;
  @override
  final String? payload;
}

class _Active extends Fake implements ActiveNotification {
  _Active(this.id, this.payload);

  @override
  final int? id;
  @override
  final String? payload;
}

// Record calls to the Android implementation without using native channels.
class _AndroidPlugin extends Fake
    implements AndroidFlutterLocalNotificationsPlugin {
  bool exactAllowed = false;
  bool failPermissionCheck = false;
  int permissionRequests = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    switch (invocation.memberName) {
      case #requestNotificationsPermission:
        permissionRequests++;
        return Future<bool>.value(true);
      case #canScheduleExactNotifications:
        if (failPermissionCheck) {
          return Future<bool>.error(StateError('Simulated permission error'));
        }
        return Future<bool>.value(exactAllowed);
      default:
        return super.noSuchMethod(invocation);
    }
  }
}

// Use the actual service, but replace its native plugin with recorded calls.
class _Notifications extends Fake implements FlutterLocalNotificationsPlugin {
  final android = _AndroidPlugin();
  final pending = <PendingNotificationRequest>[];
  final active = <ActiveNotification>[];
  final cancelledIds = <int>[];
  final schedules = <Map<Symbol, dynamic>>[];
  final displayed = <Map<Symbol, dynamic>>[];
  int initializeCalls = 0;
  int cancelAllCalls = 0;
  bool failExactSchedule = false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    switch (invocation.memberName) {
      case #initialize:
        initializeCalls++;
        return Future<bool>.value(true);
      case #getNotificationAppLaunchDetails:
        return Future<NotificationAppLaunchDetails?>.value(null);
      case #resolvePlatformSpecificImplementation:
        return android;
      case #pendingNotificationRequests:
        return Future<List<PendingNotificationRequest>>.value(List.of(pending));
      case #getActiveNotifications:
        return Future<List<ActiveNotification>>.value(List.of(active));
      case #cancel:
        cancelledIds.add(args[#id] as int);
        return Future<void>.value();
      case #cancelAll:
        cancelAllCalls++;
        return Future<void>.value();
      case #zonedSchedule:
        schedules.add(Map.of(args));
        if (failExactSchedule &&
            args[#androidScheduleMode] ==
                AndroidScheduleMode.exactAllowWhileIdle) {
          return Future<void>.error(StateError('Simulated exact alarm error'));
        }
        return Future<void>.value();
      case #show:
        displayed.add(Map.of(args));
        return Future<void>.value();
      default:
        return super.noSuchMethod(invocation);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalNotificationService service;
  late _Notifications plugin;
  String? uid;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    uid = 'student-a';
    plugin = _Notifications();
    service = LocalNotificationService.forTesting(
      notifications: plugin,
      currentUid: () => uid,
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> schedule({DateTime? date, String id = 'student-a_event1'}) {
    return service.scheduleSevenDayReminder(
      eventId: id,
      eventTitle: 'Coding Workshop',
      eventDate: date ?? DateTime.now().add(const Duration(days: 14)),
    );
  }

  Future<void> alert({bool cancelled = false, String account = 'student-a'}) {
    return service.showEventChangeAlert(
      uid: account,
      notificationId: 'notification-1',
      eventId: 'event1',
      eventTitle: 'Coding Workshop',
      message: 'has a schedule change.',
      isCancelled: cancelled,
    );
  }

  group('LocalNotificationService', () {
    test('Reminders default to enabled', () async {
      expect(await service.remindersEnabled(), isTrue);
    });

    test('Reminder preference can be disabled and enabled', () async {
      await service.setRemindersEnabled(false);
      expect(await service.remindersEnabled(), isFalse);
      await service.setRemindersEnabled(true);
      expect(await service.remindersEnabled(), isTrue);
    });

    test('Reminder preferences are isolated by signed-in account', () async {
      await service.setRemindersEnabled(false);
      uid = 'student-b';
      expect(await service.remindersEnabled(), isTrue);
      uid = 'student-a';
      expect(await service.remindersEnabled(), isFalse);
    });

    test('Guest has a separate reminder preference', () async {
      uid = null;
      await service.setRemindersEnabled(false);
      uid = 'student-a';
      expect(await service.remindersEnabled(), isTrue);
      uid = null;
      expect(await service.remindersEnabled(), isFalse);
    });

    test('Initialization runs only once and requests permission', () async {
      await service.initialize();
      await service.initialize();
      expect(plugin.initializeCalls, 1);
      expect(plugin.android.permissionRequests, 1);
    });

    test('Late booking notifies now and schedules remaining days', () async {
      await schedule(
        date: DateTime.now().add(const Duration(days: 3, hours: 12)),
      );

      expect(plugin.displayed.single[#body], contains('in 4 days'));
      expect(plugin.displayed.single[#payload], 'student-a_event1');
      expect(plugin.schedules, hasLength(3));
    });

    test('Booking on the last day only notifies now', () async {
      await schedule(date: DateTime.now().add(const Duration(hours: 5)));

      expect(plugin.displayed.single[#body], contains('less than a day'));
      expect(plugin.schedules, isEmpty);
    });

    test('Past event gets no notification', () async {
      await schedule(date: DateTime.now().subtract(const Duration(hours: 1)));

      expect(plugin.displayed, isEmpty);
      expect(plugin.schedules, isEmpty);
    });

    test('Immediate notification is shown only once per date', () async {
      final eventDate = DateTime.now().add(const Duration(days: 2));
      await schedule(date: eventDate);
      await schedule(date: eventDate);
      expect(plugin.displayed, hasLength(1));

      await schedule(date: eventDate.add(const Duration(days: 1)));
      expect(plugin.displayed, hasLength(2));
    });

    test('Early booking schedules one reminder for each of 7 days', () async {
      final eventDate = DateTime.now().add(const Duration(days: 14));
      await schedule(date: eventDate);

      expect(plugin.schedules, hasLength(7));
      expect(plugin.displayed, isEmpty);

      for (var i = 0; i < 7; i++) {
        final days = 7 - i;
        final call = plugin.schedules[i];

        expect(call[#title], 'Event reminder');
        expect(call[#body], contains('Coding Workshop'));
        expect(
          call[#body],
          contains('in $days ${days == 1 ? "day" : "days"}!'),
        );
        expect(call[#payload], 'student-a_event1');
        expect(
          (call[#scheduledDate] as tz.TZDateTime).millisecondsSinceEpoch,
          eventDate.subtract(Duration(days: days)).millisecondsSinceEpoch,
        );
        expect(
          call[#androidScheduleMode],
          AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }

      expect(plugin.schedules.map((call) => call[#id]).toSet(), hasLength(7));
    });

    test('Exact alarm is used when permission is available', () async {
      plugin.android.exactAllowed = true;
      await schedule();
      expect(plugin.schedules, hasLength(7));
      expect(
        plugin.schedules.map((call) => call[#androidScheduleMode]),
        everyElement(AndroidScheduleMode.exactAllowWhileIdle),
      );
    });

    test('Exact alarm error falls back to an inexact alarm', () async {
      plugin.android.exactAllowed = true;
      plugin.failExactSchedule = true;
      await schedule();

      expect(plugin.schedules.map((call) => call[#androidScheduleMode]), [
        for (var i = 0; i < 7; i++) ...[
          AndroidScheduleMode.exactAllowWhileIdle,
          AndroidScheduleMode.inexactAllowWhileIdle,
        ],
      ]);
    });

    test('Exact permission check error falls back to inexact alarm', () async {
      plugin.android.failPermissionCheck = true;
      await schedule();
      expect(plugin.schedules, hasLength(7));
      expect(
        plugin.schedules.map((call) => call[#androidScheduleMode]),
        everyElement(AndroidScheduleMode.inexactAllowWhileIdle),
      );
    });

    test('Cancelling a reminder removes every countdown alarm', () async {
      await schedule();
      await service.cancelReminder('student-a_event1');
      expect(
        plugin.cancelledIds,
        containsAll(plugin.schedules.map((call) => call[#id])),
      );
    });

    test('Cancelling all reminders calls the plugin', () async {
      await service.cancelAllReminders();
      expect(plugin.cancelAllCalls, 1);
    });

    test(
      'Undesired reminders are removed only for the specified account',
      () async {
        plugin.pending.addAll([
          _Pending(1, 'student-a_keep'),
          _Pending(2, 'student-a_remove'),
          _Pending(3, 'student-b_keep'),
          _Pending(4, null),
        ]);
        await service.cancelUndesiredReminders('student-a', {'student-a_keep'});
        expect(plugin.cancelledIds, [2]);
      },
    );

    test(
      'Other accounts scheduled and displayed notifications are removed',
      () async {
        plugin.pending.addAll([
          _Pending(1, 'student-a_event1'),
          _Pending(2, 'student-b_event1'),
          _Pending(3, 'fr18_update:student-a:event1:notification-1'),
          _Pending(4, 'fr18_cancel:student-b:event1'),
        ]);
        plugin.active.addAll([
          _Active(5, 'fr18_cancel:student-a:event1'),
          _Active(6, 'fr18_update:student-b:event1:notification-1'),
          _Active(null, 'student-b_event2'),
        ]);
        await service.cancelOtherAccounts('student-a');
        expect(plugin.cancelledIds, [2, 4, 6]);
      },
    );

    test('Cleanup does nothing if requested account is not current', () async {
      plugin.pending.add(_Pending(1, 'student-b_event1'));
      await service.cancelOtherAccounts('student-b');
      expect(plugin.cancelledIds, isEmpty);
    });

    test('Signing out clears notifications from previous accounts', () async {
      uid = null;
      plugin.pending.add(_Pending(1, 'student-a_event1'));
      plugin.active.add(_Active(2, 'fr18_cancel:student-a:event2'));
      await service.cancelOtherAccounts(null);
      expect(plugin.cancelledIds, [1, 2]);
    });

    test(
      'Event update creates a notification for the active account',
      () async {
        await alert();
        final call = plugin.displayed.single;
        expect(call[#title], 'Event updated');
        expect(call[#body], contains('Coding Workshop'));
        expect(call[#payload], 'fr18_update:student-a:event1:notification-1');
      },
    );

    test(
      'Event cancellation uses the cancellation title and payload',
      () async {
        await alert(cancelled: true);
        final call = plugin.displayed.single;
        expect(call[#title], 'Event cancelled');
        expect(call[#payload], 'fr18_cancel:student-a:event1');
      },
    );

    test('Event alerts are blocked for the wrong account', () async {
      await alert(account: 'student-b');
      expect(plugin.displayed, isEmpty);
    });

    test('Change alerts are not displayed on unsupported platforms', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await alert();
      expect(plugin.displayed, isEmpty);
      expect(plugin.initializeCalls, 0);
    });
  });
}