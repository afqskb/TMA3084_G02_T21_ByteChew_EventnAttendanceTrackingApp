import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class LocalNotificationService {
  LocalNotificationService._()
    : _notifications = FlutterLocalNotificationsPlugin(),
      _currentUid = (() => FirebaseAuth.instance.currentUser?.uid);

  @visibleForTesting
  LocalNotificationService.forTesting({
    required this._notifications,
    required this._currentUid,
  });

  static final LocalNotificationService instance = LocalNotificationService._();

  final FlutterLocalNotificationsPlugin _notifications;
  final String? Function() _currentUid;

  bool _initialized = false;

  String get _preferenceKey =>
      'event_reminders_enabled_${_currentUid() ?? "guest"}';

  Future<bool> remindersEnabled() async {
    final key = _preferenceKey;
    return (await SharedPreferences.getInstance()).getBool(key) ?? true;
  }

  Future<void> setRemindersEnabled(bool enabled) async {
    final key = _preferenceKey;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(key, enabled)) {
      throw StateError('Unable to save reminder preference');
    }
  }

  void Function(String)? onTap;
  String? launchPayload;

  Future<void> cancelOtherAccounts(String? uid) async {
    await initialize();

    if (_currentUid() != uid) return;

    // Check whether a notification belongs to the current account.
    bool belongsToAccount(String? payload) {
      if (uid == null || payload == null) return false;

      return payload.startsWith('${uid}_') ||
          payload.startsWith('fr18_update:$uid:') ||
          payload.startsWith('fr18_cancel:$uid:');
    }

    // Remove scheduled reminders belonging to previous accounts.
    for (final item in await _notifications.pendingNotificationRequests()) {
      if (_currentUid() != uid) return;

      if (!belongsToAccount(item.payload)) {
        await _notifications.cancel(id: item.id);
      }
    }

    // Remove displayed Android notifications from previous accounts.
    for (final item in await _notifications.getActiveNotifications()) {
      if (_currentUid() != uid) return;

      final id = item.id;

      if (id != null && !belongsToAccount(item.payload)) {
        await _notifications.cancel(id: id);
      }
    }
  }

  Future<void> cancelUndesiredReminders(String uid, Set<String> desired) async {
    await initialize();
    for (final item in await _notifications.pendingNotificationRequests()) {
      final payload = item.payload;
      if (payload != null &&
          payload.startsWith('${uid}_') &&
          !desired.contains(payload)) {
        await _notifications.cancel(id: item.id);
      }
    }
  }

  // Generate a stable notification ID.
  int _notificationId(String eventId) {
    int hash = 0;

    for (final unit in eventId.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }

    return hash;
  }

  Future<void> initialize() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kuala_Lumpur'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const settings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) onTap?.call(payload);
      },
    );
    final launch = await _notifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      launchPayload = launch?.notificationResponse?.payload;
    }

    _initialized = true;

    if (!kIsWeb) {
      await requestPermission();
    }
  }

  Future<void> requestPermission() async {
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await android?.requestNotificationsPermission();
  }

  Future<void> scheduleSevenDayReminder({
    required String eventId,
    required String eventTitle,
    required DateTime eventDate,
  }) async {
    await initialize();

    final now = DateTime.now();
    if (!eventDate.isAfter(now)) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'event_reminders',
        'Event Reminders',
        channelDescription: 'Reminders for booked events',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    var exact = false;
    try {
      exact = await android?.canScheduleExactNotifications() ?? false;
    } catch (e) {
      debugPrint('FR17 exact permission check failed: $e');
    }

    // Countdown: one reminder for each of the last 7 days before the event.
    for (var days = 7; days >= 1; days--) {
      final reminderDate = eventDate.subtract(Duration(days: days));
      if (!reminderDate.isAfter(now)) continue;

      final scheduledDate = tz.TZDateTime.from(reminderDate, tz.local);

      Future<void> schedule(AndroidScheduleMode mode) =>
          _notifications.zonedSchedule(
            id: _notificationId('$eventId#$days'),
            title: 'Event reminder',
            body:
                'Your event "$eventTitle" is happening in '
                '$days ${days == 1 ? "day" : "days"}!',
            scheduledDate: scheduledDate,
            notificationDetails: details,
            androidScheduleMode: mode,
            payload: eventId,
          );

      if (exact) {
        try {
          await schedule(AndroidScheduleMode.exactAllowWhileIdle);
          debugPrint('FR17 exact alarm scheduled: $scheduledDate');
          continue;
        } catch (e) {
          debugPrint('FR17 exact scheduling failed, using fallback: $e');
        }
      }
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      debugPrint('FR17 inexact alarm scheduled: $scheduledDate');
    }

    // Already inside the 7-day window: notify once, straight away.
    if (eventDate.subtract(const Duration(days: 7)).isAfter(now)) return;

    final prefs = await SharedPreferences.getInstance();
    final shownKey =
        'countdown_now_${eventId}_${eventDate.millisecondsSinceEpoch}';
    if (prefs.getBool(shownKey) ?? false) return;

    final daysLeft = (eventDate.difference(now).inMinutes / 1440).ceil();

    await _notifications.show(
      id: _notificationId('$eventId#now'),
      title: 'Event reminder',
      body: daysLeft <= 1
          ? 'Your event "$eventTitle" is less than a day away!'
          : 'Your event "$eventTitle" is happening in $daysLeft days!',
      notificationDetails: details,
      payload: eventId,
    );
    await prefs.setBool(shownKey, true);
  }

  // FR-18: Display an immediate booked event change alert.
  Future<void> showEventChangeAlert({
    required String uid,
    required String notificationId,
    required String eventId,
    required String eventTitle,
    required String message,
    required bool isCancelled,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    await initialize();

    if (_currentUid() != uid) {
      return;
    }

    await _notifications.show(
      id: _notificationId('fr18_${uid}_$notificationId'),
      title: isCancelled ? 'Event cancelled' : 'Event updated',
      body: '$eventTitle $message',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'event_changes',
          'Event Changes',
          channelDescription: 'Updates and cancellations for booked events',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: isCancelled
          ? 'fr18_cancel:$uid:$eventId'
          : 'fr18_update:$uid:$eventId:$notificationId',
    );
  }

  Future<void> cancelReminder(String eventId) async {
    await initialize();
    await _notifications.cancel(id: _notificationId(eventId));
    for (var days = 7; days >= 1; days--) {
      await _notifications.cancel(id: _notificationId('$eventId#$days'));
    }
  }

  Future<void> cancelAllReminders() async {
    await initialize();
    await _notifications.cancelAll();
  }
}