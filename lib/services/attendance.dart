import 'package:event_tracking_app/services/connectivity_service.dart';

import 'event_expiry.dart';

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../shared/app_themes.dart';

import 'local_notification_service.dart';

import 'package:flutter/foundation.dart';

enum _NotificationSaveResult { created, alreadyExists, failed }

class EventNotificationItem {
  EventNotificationItem({
    required this.id,
    required this.event,
    required this.message,
    required this.isUpdateAlert,
    required this.timestamp,
    this.forOrganiser = false,
  });

  final String id;
  final Map event;
  final String message;
  final bool isUpdateAlert;
  final DateTime timestamp;
  final bool forOrganiser;
}

// Firestore events use transactions; non-remote events use local bookings.
class Attendance extends ChangeNotifier {
  @visibleForTesting
  Attendance.forTesting({
    Iterable<String> bookedIds = const [],
    String role = 'student',
  }) : _testRole = role,
       _authOverride = null,
       _firestoreOverride = null,
       _notificationsOverride = null {
    _remoteIds.addAll(bookedIds);
  }

  final String? _testRole;
  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _firestoreOverride;
  final LocalNotificationService? _notificationsOverride;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  LocalNotificationService get _notifications =>
      _notificationsOverride ?? LocalNotificationService.instance;

  Attendance._({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    LocalNotificationService? notifications,
  }) : _testRole = null,
       _authOverride = auth,
       _firestoreOverride = firestore,
       _notificationsOverride = notifications {
    _startListening();
  }

  // Use the same production listeners with in-memory dependencies in tests.
  @visibleForTesting
  factory Attendance.withServices({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required LocalNotificationService notifications,
  }) => Attendance._(
    auth: auth,
    firestore: firestore,
    notifications: notifications,
  );

  StreamSubscription<User?>? _authSub;

  @visibleForTesting
  bool get streamsReady => _eventsReady && _bookingsReady;

  @visibleForTesting
  Future<void> waitForPendingWork() async {
    await _eventChangeQueue;
    await _reminderQueue;
  }

  void _startListening() {
    _authSub = _auth.authStateChanges().listen((user) {
      _profileSub?.cancel();
      _eventSub?.cancel();
      _bookingSub?.cancel();
      _clearBookedEventListeners();
      _resetReminders(user?.uid);

      remoteEvents.clear();
      _remoteIds.clear();
      _bookedAt.clear();
      _lastSnapshots.clear();
      _alerts.clear();
      _organiserAlerts.clear();

      if (user != null) {
        final generation = _reminderGeneration;
        String? activeRole;
        int eventRevision = 0;

        _profileSub = _firestore
            .collection('byteChew')
            .doc(user.uid)
            .snapshots()
            .listen(
              (profile) {
                if (_auth.currentUser?.uid != user.uid ||
                    generation != _reminderGeneration) {
                  return;
                }

                final role = (profile.data()?['role'] ?? 'public')
                    .toString()
                    .trim()
                    .toLowerCase();

                if (activeRole == role) return;

                activeRole = role;
                final revision = ++eventRevision;

                _eventSub?.cancel();
                _eventsReady = false;
                _reminderSyncRevision++;

                remoteEvents.clear();
                _lastSnapshots.clear();

                notifyListeners();

                Query<Map<String, dynamic>> query = _firestore
                    .collection('events')
                    .where('status', isEqualTo: 'published');

                if ([
                  'student',
                  'staff',
                  'organizer',
                  'organiser',
                  'admin',
                ].contains(role)) {
                  query = query.where(
                    'visibility',
                    whereIn: ['public', 'university'],
                  );
                } else {
                  query = query.where('visibility', isEqualTo: 'public');
                }

                _eventSub = query
                    .snapshots(includeMetadataChanges: true)
                    .listen(
                      (snap) {
                        if (_auth.currentUser?.uid != user.uid ||
                            generation != _reminderGeneration ||
                            revision != eventRevision) {
                          return;
                        }

                        _onEventsSnapshot(snap);
                      },
                      onError: (Object e) {
                        if (generation != _reminderGeneration ||
                            revision != eventRevision) {
                          return;
                        }

                        _eventsReady = false;
                        remoteEvents.clear();
                        notifyListeners();

                        debugPrint('Event loading error: $e');
                      },
                    );
              },
              onError: (Object e) {
                if (generation != _reminderGeneration) return;

                eventRevision++;
                activeRole = null;
                _eventSub?.cancel();
                _eventsReady = false;
                _reminderSyncRevision++;

                remoteEvents.clear();
                _lastSnapshots.clear();
                notifyListeners();

                debugPrint('Profile loading error: $e');
              },
            );

        _bookingSub = _firestore
            .collection('byteChew')
            .doc(user.uid)
            .collection('eventBookings')
            .snapshots(includeMetadataChanges: true)
            .listen((snap) {
              if (_auth.currentUser?.uid != user.uid) return;
              _remoteIds.clear();
              _bookedAt.clear();

              for (final d in snap.docs) {
                _remoteIds.add(d.id.toString());
                final stamp = d.data()['bookedAt'];
                if (stamp is Timestamp) _bookedAt[d.id] = stamp.toDate();
              }

              _bookingsReady =
                  !snap.metadata.isFromCache && !snap.metadata.hasPendingWrites;

              if (_bookingsReady) {
                _syncBookedEventListeners(user.uid);
              }

              _reconcileBookedAlerts();
              _syncReminders();
              notifyListeners();
            }, onError: (Object e) => debugPrint('$e'));
      }

      notifyListeners();
    });
  }

  @override
  void dispose() {
    _reminderGeneration++;
    _reminderSyncRevision++;
    _reminderTimer?.cancel();
    unawaited(_authSub?.cancel());
    unawaited(_profileSub?.cancel());
    unawaited(_eventSub?.cancel());
    unawaited(_bookingSub?.cancel());
    _clearBookedEventListeners();
    super.dispose();
  }

  StreamSubscription? _eventSub, _bookingSub, _profileSub;

  final _bookedEventSubs =
      <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};
  bool _eventsReady = false;
  bool _bookingsReady = false;
  int _reminderGeneration = 0;
  int _reminderSyncRevision = 0;
  final _savedReminderHistory = <String>{};
  final _bookedAt = <String, DateTime>{};
  Timer? _reminderTimer;
  final Map<String, String> _scheduledReminders = {};
  Future<void> _reminderQueue = Future<void>.value();
  Future<void> _eventChangeQueue = Future<void>.value();

  final _processingCancellationAlerts = <String>{};
  final _savedCancellationAlerts = <String>{};
  final _cancelledEventIds = <String>{};
  final _latestBookedEventSnapshots = <String, Map<String, dynamic>>{};

  bool get _supportsLocalNotifications =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _resetReminders(String? uid) {
    _eventsReady = false;
    _bookingsReady = false;
    _reminderGeneration++;
    _reminderSyncRevision++;
    _reminderTimer?.cancel();
    _savedReminderHistory.clear();
    _processingCancellationAlerts.clear();
    _savedCancellationAlerts.clear();
    _cancelledEventIds.clear();
    _latestBookedEventSnapshots.clear();

    if (!_supportsLocalNotifications) return;
    _reminderQueue = _reminderQueue.then((_) async {
      try {
        await _notifications.cancelOtherAccounts(uid);
        _scheduledReminders.clear();
      } catch (e) {
        debugPrint('Reminder cleanup error: $e');
      }
    });

    if (uid != null) {
      _reminderTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (_auth.currentUser?.uid == uid && _bookingsReady) {
          _syncBookedEventListeners(uid);

          for (final item in _alerts.values.toList()) {
            final id = item.event['id'].toString();

            if (item.id == 'cancel_$id') {
              unawaited(_processCancellationAlert(uid, item));
            }
          }

          for (final entry in _latestBookedEventSnapshots.entries.toList()) {
            if (_remoteIds.contains(entry.key) &&
                !_cancelledEventIds.contains(entry.key)) {
              _checkPersistentEventChange(uid, entry.key, entry.value);
            }
          }
        }

        _syncReminders();
      });
    }
  }

  // FR-18: Stop monitoring booked events when switching accounts.
  void _clearBookedEventListeners() {
    for (final subscription in _bookedEventSubs.values) {
      unawaited(subscription.cancel());
    }

    _bookedEventSubs.clear();
  }

  // FR-18: Monitor individual confirmed bookings.
  void _syncBookedEventListeners(String uid) {
    if (_auth.currentUser?.uid != uid) {
      return;
    }

    final generation = _reminderGeneration;

    // Stop monitoring events that are no longer booked.
    for (final id in _bookedEventSubs.keys.toList()) {
      if (!_remoteIds.contains(id)) {
        final subscription = _bookedEventSubs.remove(id);

        if (subscription != null) {
          unawaited(subscription.cancel());
        }
      }
    }

    // Monitor each confirmed booked event.
    for (final id in _remoteIds) {
      if (_bookedEventSubs.containsKey(id)) {
        continue;
      }

      _bookedEventSubs[id] = _firestore
          .collection('events')
          .doc(id)
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              if (_auth.currentUser?.uid != uid ||
                  generation != _reminderGeneration ||
                  !_remoteIds.contains(id)) {
                return;
              }

              if (snapshot.metadata.isFromCache ||
                  snapshot.metadata.hasPendingWrites) {
                return;
              }

              final data = snapshot.data();

              if (data == null) return;

              final event = <String, dynamic>{
                ...data,
                'id': id,
                'remote': true,
              };

              final status = (event['status'] ?? '')
                  .toString()
                  .trim()
                  .toLowerCase();

              if (status != 'cancelled' &&
                  status != 'canceled' &&
                  event['cancelled'] != true &&
                  event['isCancelled'] != true) {
                if (status == 'published' && !_cancelledEventIds.contains(id)) {
                  _latestBookedEventSnapshots[id] = Map.from(event);
                  _checkPersistentEventChange(uid, id, event);
                } else {
                  _latestBookedEventSnapshots.remove(id);
                }
                return;
              }

              // FR-18: Remember confirmed event cancellation.
              final newlyCancelled = _cancelledEventIds.add(id);
              _latestBookedEventSnapshots.remove(id);

              if (newlyCancelled && _supportsLocalNotifications) {
                _reminderSyncRevision++;

                _reminderQueue = _reminderQueue.then((_) async {
                  try {
                    final reminderId = '${uid}_$id';

                    await _notifications.cancelReminder(reminderId);

                    _scheduledReminders.remove(reminderId);
                  } catch (e) {
                    debugPrint(
                      'Unable to cancel reminder for cancelled event: $e',
                    );
                  }
                });
              }

              final item = EventNotificationItem(
                id: 'cancel_$id',
                event: event,
                message: 'has been cancelled.',
                isUpdateAlert: true,
                timestamp: DateTime.now(),
              );

              _alerts[id] = item;

              unawaited(_processCancellationAlert(uid, item));

              remoteEvents.removeWhere(
                (e) => (e as Map)['id'].toString() == id,
              );

              _syncReminders();
              notifyListeners();
            },
            onError: (Object e) {
              debugPrint('Booked event monitoring error: $id: $e');

              if (_auth.currentUser?.uid == uid &&
                  generation == _reminderGeneration) {
                _bookedEventSubs.remove(id);
              }
            },
          );
    }
  }

  // FR-18: Save cancellation history and prevent repeated alerts.
  Future<void> _processCancellationAlert(
    String uid,
    EventNotificationItem item,
  ) async {
    final id = item.event['id'].toString();
    final generation = _reminderGeneration;

    bool stillCurrent() =>
        _auth.currentUser?.uid == uid &&
        generation == _reminderGeneration &&
        _remoteIds.contains(id) &&
        _bookingsReady;

    if (!stillCurrent() ||
        _savedCancellationAlerts.contains(id) ||
        _processingCancellationAlerts.contains(id)) {
      return;
    }

    _processingCancellationAlerts.add(id);

    try {
      final result = await _saveNotificationResult(item);

      if (!stillCurrent() || result == _NotificationSaveResult.failed) {
        return;
      }

      _savedCancellationAlerts.add(id);

      if (result == _NotificationSaveResult.created) {
        await _showEventChangeAlert(uid, item, isCancelled: true);
      }
    } catch (e) {
      debugPrint('Cancellation notification error: $e');
    } finally {
      if (generation == _reminderGeneration) {
        _processingCancellationAlerts.remove(id);
      }
    }
  }

  // FR-18: Remember approved event details across app restarts.
  void _checkPersistentEventChange(
    String uid,
    String id,
    Map<String, dynamic> event,
  ) {
    final generation = _reminderGeneration;
    final bookedAt = _bookedAt[id];

    if (bookedAt == null || _cancelledEventIds.contains(id)) {
      return;
    }

    _eventChangeQueue = _eventChangeQueue.then((_) async {
      try {
        bool stillCurrent() =>
            _auth.currentUser?.uid == uid &&
            generation == _reminderGeneration &&
            _remoteIds.contains(id) &&
            _bookedAt[id] == bookedAt &&
            !_cancelledEventIds.contains(id) &&
            _bookingsReady;

        if (!stillCurrent()) return;

        final prefs = await SharedPreferences.getInstance();

        if (!stillCurrent()) return;

        final key = 'fr18_snapshot_${uid}_$id';

        final latest = <String, dynamic>{
          'booking': bookedAt.microsecondsSinceEpoch,
          'date': _formatDateLabel(event['date']),
          'time': _formatTimeLabel(event),
          'venue': _venueLabel(event),
        };

        final stored = prefs.getString(key);

        if (stored != null) {
          Map<String, dynamic>? previous;

          try {
            final decoded = jsonDecode(stored);

            if (decoded is Map<String, dynamic>) {
              previous = decoded;
            }
          } catch (_) {
            // Invalid local data will be replaced.
          }

          if (previous != null && previous['booking'] == latest['booking']) {
            final changes = <String>[];

            for (final field in ['date', 'time', 'venue']) {
              final before = previous[field]?.toString() ?? '';
              final after = latest[field]?.toString() ?? '';

              if (before != after) {
                changes.add(
                  '$field has been changed from '
                  '"${before.isEmpty ? 'N/A' : before}" to '
                  '"${after.isEmpty ? 'N/A' : after}"',
                );
              }
            }

            if (changes.isNotEmpty) {
              final item = EventNotificationItem(
                id: _newNotificationId(
                  'change_${bookedAt.microsecondsSinceEpoch}',
                  id,
                  event,
                ),
                event: Map.from(event),
                message: '${changes.join(' and ')}. Check it out!',
                isUpdateAlert: true,
                timestamp: DateTime.now(),
              );

              if (!stillCurrent()) return;

              final result = await _saveNotificationResult(item);

              if (result == _NotificationSaveResult.failed || !stillCurrent()) {
                return;
              }

              _alerts[id] = item;
              notifyListeners();

              if (result == _NotificationSaveResult.created) {
                await _showEventChangeAlert(uid, item);
              }
            }
          }
        }

        if (stillCurrent()) {
          await prefs.setString(key, jsonEncode(latest));
        }
      } catch (e) {
        debugPrint('Event change comparison error: $e');
      }
    });
  }

  // FR-18: Display Android alerts independently of in-app history.
  Future<void> _showEventChangeAlert(
    String uid,
    EventNotificationItem item, {
    bool isCancelled = false,
  }) async {
    if (!_supportsLocalNotifications || _auth.currentUser?.uid != uid) {
      return;
    }

    try {
      await _notifications.showEventChangeAlert(
        uid: uid,
        notificationId: item.id,
        eventId: item.event['id'].toString(),
        eventTitle: item.event['title']?.toString() ?? 'Booked event',
        message: item.message,
        isCancelled: isCancelled,
      );
    } catch (e) {
      debugPrint('Unable to display event change alert: $e');
    }
  }

  void refreshReminderPreferences() => _syncReminders();

  void _syncReminders() {
    if (!_supportsLocalNotifications || !_eventsReady || !_bookingsReady) {
      debugPrint('FR17 waiting: events=$_eventsReady bookings=$_bookingsReady');
      return;
    }
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final generation = _reminderGeneration;
    final revision = ++_reminderSyncRevision;
    final desired = <String, Map<String, dynamic>>{};
    final dueReminders = <EventNotificationItem>[];

    for (final raw in remoteEvents) {
      final event = Map<String, dynamic>.from(raw as Map);
      final id = event['id'].toString();
      if (!_remoteIds.contains(id)) continue;

      if (_cancelledEventIds.contains(id) ||
          event['cancelled'] == true ||
          event['isCancelled'] == true) {
        continue;
      }
      final date = parseEventDate(event['date']);
      final bookedAt = _bookedAt[id];
      if (date == null || bookedAt == null) {
        debugPrint('FR17 skipped: missing date or booking timestamp');
        continue;
      }
      final due = date.subtract(const Duration(days: 7));
      debugPrint(
        'FR17 due=${due.toIso8601String()} booked=${bookedAt.toIso8601String()}',
      );
      if (!bookedAt.isBefore(due)) continue;
      final now = DateTime.now();

      if (!date.isAfter(now)) continue;

      // Retain due reminders until the event starts; Android may deliver late.
      {
        desired['${uid}_$id'] = {
          'title': event['title']?.toString() ?? 'Upcoming event',
          'date': date,
        };
      }

      if (!due.isAfter(now) && !_savedReminderHistory.contains(id)) {
        dueReminders.add(
          EventNotificationItem(
            id: 'fr17_reminder_$id',
            event: event,
            message: 'is coming up. Check your event details!',
            isUpdateAlert: false,
            timestamp: due,
          ),
        );
      }
    }

    _reminderQueue = _reminderQueue.then((_) async {
      bool stillCurrent() =>
          generation == _reminderGeneration &&
          revision == _reminderSyncRevision &&
          _auth.currentUser?.uid == uid;
      if (!stillCurrent()) return;
      final service = _notifications;
      try {
        // FR-17: Save in-app history independently of
        // Android notification permissions and preferences.
        for (final item in dueReminders) {
          if (!stillCurrent()) return;

          final eventId = item.event['id'].toString();

          if (!_remoteIds.contains(eventId) ||
              _cancelledEventIds.contains(eventId) ||
              _savedReminderHistory.contains(eventId)) {
            continue;
          }

          final saved = await _saveNotification(item);
          debugPrint('FR17 history saved or already exists: $saved');

          if (!stillCurrent()) return;

          if (saved) {
            _savedReminderHistory.add(eventId);
          }
        }
        // Remove obsolete Android reminders before saving history.
        final enabled = await service.remindersEnabled();

        if (!stillCurrent()) return;

        if (!enabled) desired.clear();

        await service.cancelUndesiredReminders(uid, desired.keys.toSet());

        for (final id in _scheduledReminders.keys.toList()) {
          if (!stillCurrent()) return;

          if (!desired.containsKey(id)) {
            await service.cancelReminder(id);
            _scheduledReminders.remove(id);
          }
        }

        for (final entry in desired.entries) {
          if (!stillCurrent()) return;
          final id = entry.key;
          final title = entry.value['title'] as String;
          final date = entry.value['date'] as DateTime;
          final due = date.subtract(const Duration(days: 7));

          if (!due.isAfter(DateTime.now())) continue;

          final signature = '$title|${date.millisecondsSinceEpoch}';
          if (_scheduledReminders[id] == signature) continue;

          // FR-17: Only one reminder per user per event.
          final eventId = id.substring(uid.length + 1);

          final history = await _firestore
              .collection('byteChew')
              .doc(uid)
              .collection('notifications')
              .doc('fr17_reminder_$eventId')
              .get(const GetOptions(source: Source.server));

          if (!stillCurrent()) return;

          if (history.exists) {
            _savedReminderHistory.add(eventId);
            await service.cancelReminder(id);
            _scheduledReminders.remove(id);
            continue;
          }

          await service.cancelReminder(id);
          _scheduledReminders.remove(id);
          if (!stillCurrent()) return;
          await service.scheduleSevenDayReminder(
            eventId: id,
            eventTitle: title,
            eventDate: date,
          );
          _scheduledReminders[id] = signature;
          debugPrint('FR17 scheduling call completed');
        }
      } catch (e) {
        debugPrint('FR17 synchronization error: $e');
      }
    });
  }

  final List remoteEvents = [];

  // Compute on access so expiry does not depend on a Firestore update.
  List<Map<String, dynamic>> get activeEvents => remoteEvents
      .map((event) => Map<String, dynamic>.from(event as Map))
      .where(isActiveEvent)
      .toList();

  final _remoteIds = <String>{};
  final _lastSnapshots = <String, Map>{};
  final _alerts = <String, EventNotificationItem>{};
  final _organiserAlerts = <String, EventNotificationItem>{};

  // ========================================
  // FIRESTORE IN-APP NOTIFICATIONS
  // ========================================

  CollectionReference<Map<String, dynamic>> get _notificationCollection {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      throw StateError('User is not signed in.');
    }

    return _firestore
        .collection('byteChew')
        .doc(uid)
        .collection('notifications');
  }

  // Stream used by the in-app Notifications screen.
  Stream<QuerySnapshot<Map<String, dynamic>>> get notificationsStream {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      return const Stream.empty();
    }

    return _firestore
        .collection('byteChew')
        .doc(uid)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Shared visibility check for notification history and unread badge.
  bool shouldShowNotification(
    String notificationId,
    Map<String, dynamic> data,
  ) {
    final rawEvent = data['event'];

    if (rawEvent is! Map) {
      return false;
    }

    final event = Map<String, dynamic>.from(rawEvent);
    final id = (event['id'] ?? data['eventId'] ?? '').toString().trim();

    if (id.isEmpty) {
      return false;
    }

    // Preserve organiser notification history.
    if (notificationId.startsWith('org_')) {
      return true;
    }

    // Preserve event cancellation notifications.
    if (notificationId.startsWith('cancel_')) {
      return true;
    }

    // Hide obsolete reminders.
    if (notificationId.startsWith('fr17_reminder_')) {
      return _remoteIds.contains(id) &&
          !_cancelledEventIds.contains(id) &&
          event['cancelled'] != true &&
          event['isCancelled'] != true &&
          event['status'] != 'cancelled';
    }

    // Hide attendee update alerts after attendance is withdrawn.
    if (notificationId.startsWith('change_')) {
      return _remoteIds.contains(id);
    }

    return true;
  }

  // Save notification history without creating duplicate entries.
  Future<_NotificationSaveResult> _saveNotificationResult(
    EventNotificationItem item,
  ) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      return _NotificationSaveResult.failed;
    }

    try {
      final db = _firestore;

      final ref = db
          .collection('byteChew')
          .doc(uid)
          .collection('notifications')
          .doc(item.id);

      return await db.runTransaction<_NotificationSaveResult>((
        transaction,
      ) async {
        final existing = await transaction.get(ref);

        if (_auth.currentUser?.uid != uid) {
          return _NotificationSaveResult.failed;
        }

        if (existing.exists) {
          return _NotificationSaveResult.alreadyExists;
        }

        if (!item.forOrganiser) {
          final eventId = item.event['id']?.toString() ?? '';

          final booking = await transaction.get(
            db
                .collection('byteChew')
                .doc(uid)
                .collection('eventBookings')
                .doc(eventId),
          );

          if (!booking.exists || _auth.currentUser?.uid != uid) {
            return _NotificationSaveResult.failed;
          }
          if (item.id.startsWith('fr17_reminder_') ||
              item.id.startsWith('change_')) {
            final latestEvent = await transaction.get(
              db.collection('events').doc(eventId),
            );

            final latest = latestEvent.data();

            if (latest == null ||
                latest['status'] != 'published' ||
                latest['cancelled'] == true ||
                latest['isCancelled'] == true ||
                _auth.currentUser?.uid != uid) {
              return _NotificationSaveResult.failed;
            }
          }
        }

        transaction.set(ref, {
          'eventId': item.event['id']?.toString() ?? '',
          'event': Map<String, dynamic>.from(item.event),
          'message': item.message,
          'isUpdateAlert': item.isUpdateAlert,
          'timestamp': FieldValue.serverTimestamp(),
          'isRead': false,
        });

        return _NotificationSaveResult.created;
      });
    } catch (e) {
      debugPrint('Unable to save notification: $e');
      return _NotificationSaveResult.failed;
    }
  }

  // Preserve existing FR-17 and organiser notification behaviour.
  Future<bool> _saveNotification(EventNotificationItem item) async {
    final result = await _saveNotificationResult(item);

    return result != _NotificationSaveResult.failed;
  }

  // Remove attendee notifications after cancelling a booking.
  Future<void> _removeBookingNotifications(String uid, String eventId) async {
    try {
      final notifications = _firestore
          .collection('byteChew')
          .doc(uid)
          .collection('notifications');

      final snapshot = await notifications
          .where('eventId', isEqualTo: eventId)
          .get();

      final batch = _firestore.batch();
      var hasChanges = false;

      for (final doc in snapshot.docs) {
        // Preserve organiser notifications.
        if (doc.id.startsWith('org_')) continue;

        batch.delete(doc.reference);
        hasChanges = true;
      }

      if (hasChanges) {
        await batch.commit().timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      debugPrint('Unable to remove booking notifications: $e');
    }
  }

  // Called when the user opens a notification.
  Future<bool> markNotificationRead(String notificationId) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return false;

    try {
      await _notificationCollection
          .doc(notificationId)
          .update({'isRead': true})
          .timeout(const Duration(seconds: 10));

      return _auth.currentUser?.uid == uid;
    } catch (e) {
      debugPrint('Unable to mark notification as read: $e');
      return false;
    }
  }

  // Generate a unique ID for each new event update.
  String _newNotificationId(String prefix, String eventId, Map event) {
    final updated = event['updatedAt'];
    if (updated is Timestamp) {
      return '${prefix}_${eventId}_${updated.seconds}_${updated.nanoseconds}';
    }
    return '${prefix}_${eventId}_${DateTime.now().microsecondsSinceEpoch}';
  }

  static const _trackedFields = [
    'title',
    'date',
    'time',
    'endDate',
    'locationName',
    'venue',
    'location',
    'description',
    'category',
    'visibility',
    'status',
    'capacity',
    'registrationOpen',
  ];

  bool _isOwnedByCurrentUser(Map event) {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) return false;

    final owners = [
      event['organizerId'],
      event['organiserId'],
      event['createdBy'],
      event['ownerId'],
      event['userId'],
    ];

    for (final owner in owners) {
      if (owner != null && owner.toString().trim() == uid) {
        return true;
      }
    }

    return false;
  }

  String _formatDateLabel(dynamic raw) {
    if (raw == null) return '';

    final dt = parseEventDate(raw);

    if (dt != null) {
      return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }

    return raw.toString().trim();
  }

  String _formatTimeLabel(Map snapshot) {
    final explicitTime = (snapshot['time'] ?? snapshot['startTime'] ?? '')
        .toString()
        .trim();

    if (explicitTime.isNotEmpty) return explicitTime;

    final dt = parseEventDate(snapshot['date']);

    if (dt != null) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }

    return '';
  }

  String _venueLabel(Map snapshot) {
    return (snapshot['locationName'] ??
            snapshot['venue'] ??
            snapshot['location'] ??
            '')
        .toString()
        .trim();
  }

  String? _buildFieldChangeSummary(Map prev, Map latest) {
    final changes = <String>[];

    final prevDate = _formatDateLabel(prev['date']);
    final nextDate = _formatDateLabel(latest['date']);

    if (prevDate != nextDate && (prevDate.isNotEmpty || nextDate.isNotEmpty)) {
      changes.add(
        'date has been changed from "${prevDate.isEmpty ? 'N/A' : prevDate}" to "${nextDate.isEmpty ? 'N/A' : nextDate}"',
      );
    }

    final prevTime = _formatTimeLabel(prev);
    final nextTime = _formatTimeLabel(latest);

    if (prevTime != nextTime && (prevTime.isNotEmpty || nextTime.isNotEmpty)) {
      changes.add(
        'time has been changed from "${prevTime.isEmpty ? 'N/A' : prevTime}" to "${nextTime.isEmpty ? 'N/A' : nextTime}"',
      );
    }

    final prevVenue = _venueLabel(prev);
    final nextVenue = _venueLabel(latest);

    if (prevVenue != nextVenue &&
        (prevVenue.isNotEmpty || nextVenue.isNotEmpty)) {
      changes.add(
        'venue has been changed from "${prevVenue.isEmpty ? 'N/A' : prevVenue}" to "${nextVenue.isEmpty ? 'N/A' : nextVenue}"',
      );
    }

    if (changes.isEmpty) return null;

    return '${changes.join(' and ')} check it out';
  }

  void _onEventsSnapshot(QuerySnapshot snap) {
    final publishedEvents = <Map<String, dynamic>>[];

    for (final doc in snap.docs) {
      final idStr = doc.id.toString();
      final data = Map<String, dynamic>.from(doc.data() as Map);

      data['id'] = idStr;
      data['remote'] = true;

      final statusNorm = (data['status'] ?? 'published')
          .toString()
          .trim()
          .toLowerCase();

      if (statusNorm == 'published' &&
          !_cancelledEventIds.contains(idStr) &&
          data['cancelled'] != true &&
          data['isCancelled'] != true) {
        publishedEvents.add(data);
      }

      _evaluateEventChange(idStr, data);
    }

    // An event leaving this filtered query is not proof of cancellation.
    // It may be pending approval or no longer visible to this account.
    remoteEvents
      ..clear()
      ..addAll(publishedEvents);

    _eventsReady =
        !snap.metadata.isFromCache && !snap.metadata.hasPendingWrites;

    final uid = _auth.currentUser?.uid;

    if (uid != null && _eventsReady && _bookingsReady) {
      _syncBookedEventListeners(uid);
    }

    _reconcileBookedAlerts();
    _syncReminders();
    notifyListeners();
  }

  void _evaluateEventChange(String id, Map latest) {
    final prev = _lastSnapshots[id];
    _lastSnapshots[id] = Map.from(latest);

    if (prev == null) return;

    var fieldChanged = false;

    for (final field in _trackedFields) {
      if ('${prev[field] ?? ''}' != '${latest[field] ?? ''}') {
        fieldChanged = true;
        break;
      }
    }

    final detailSummary = _buildFieldChangeSummary(prev, latest);

    // Notify organiser if one of their events was changed.
    if (fieldChanged && _isOwnedByCurrentUser(latest)) {
      final item = EventNotificationItem(
        id: _newNotificationId('org_change', id, latest),
        event: Map.from(latest),
        message: detailSummary ?? 'was updated.',
        isUpdateAlert: true,
        timestamp: DateTime.now(),
        forOrganiser: true,
      );

      _organiserAlerts[id] = item;
      unawaited(_saveNotification(item));
    }

    // FR-18 attendee alerts are handled by individual booked event listeners.
  }

  void _reconcileBookedAlerts() {
    _alerts.removeWhere((id, _) => !_remoteIds.contains(id));

    _latestBookedEventSnapshots.removeWhere(
      (id, _) => !_remoteIds.contains(id),
    );
  }

  Map<String, dynamic> current(Map e) {
    final id = e['id'].toString();

    // Always prefer the latest published event details.
    for (final x in remoteEvents) {
      final xm = Map.from(x as Map);

      if (xm['id'].toString() == id) {
        return Map<String, dynamic>.from(xm);
      }
    }

    // Preserve cancellation details when the event is no longer published.
    final alert = _alerts[id];

    if (alert != null) {
      return Map<String, dynamic>.from(alert.event);
    }

    final orgAlert = _organiserAlerts[id];

    if (orgAlert != null) {
      return Map<String, dynamic>.from(orgAlert.event);
    }

    return Map<String, dynamic>.from(e);
  }

  static final _instance = Attendance._();

  @visibleForTesting
  static Attendance? testInstance;

  static Attendance get instance => testInstance ?? _instance;

  final _bookings = <String, Set<String>>{};

  String get _uid =>
      _testRole != null ? 'attendance-test' : _auth.currentUser?.uid ?? 'guest';

  Set<String> get _ids => _bookings.putIfAbsent(_uid, () => <String>{});

  bool booked(Map event) => (event['remote'] == true ? _remoteIds : _ids)
      .contains(event['id'].toString());

  List get events =>
      [...remoteEvents].where((e) => booked(Map.from(e as Map))).toList();

  List get bookingAlerts {
    final byId = <String, EventNotificationItem>{};

    for (final entry in _alerts.entries) {
      if (_remoteIds.contains(entry.key)) {
        byId[entry.key] = entry.value;
      }
    }

    return byId.values.toList();
  }

  List get organiserChangeAlerts => _organiserAlerts.values.toList();

  int _safeInt(dynamic value) {
    if (value is num && value.isFinite) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  int count(Map event) {
    final idStr = event['id'].toString();

    if (event['remote'] == true) {
      return _safeInt(current(event)['attendeeCount']);
    }

    var localCount = 0;

    for (final ids in _bookings.values) {
      if (ids.contains(idStr)) {
        localCount += 1;
      }
    }

    return _safeInt(event['attendeeCount']) + localCount;
  }

  bool isAudienceAllowed(Map event, String role) {
    final rawVis = event['visibility']?.toString().trim().toLowerCase() ?? '';
    final vis = rawVis.isEmpty ? 'public' : rawVis;
    final r = role.trim().toLowerCase();

    if (vis == 'public') {
      return [
        'public',
        'student',
        'organizer',
        'organiser',
        'admin',
        'staff',
      ].contains(r);
    }

    return vis == 'university' &&
        ['student', 'organizer', 'organiser', 'admin', 'staff'].contains(r);
  }

  bool canBook(Map event) {
    if (event['remote'] == true &&
        !remoteEvents.any(
          (e) => (e as Map)['id'].toString() == event['id'].toString(),
        )) {
      return false;
    }

    final latest = current(event);

    final status = (latest['status'] ?? 'published')
        .toString()
        .trim()
        .toLowerCase();

    if (status == 'cancelled' ||
        status == 'canceled' ||
        latest['cancelled'] == true ||
        latest['isCancelled'] == true ||
        (latest['remote'] == true && status != 'published')) {
      return false;
    }

    final capacity = _safeInt(latest['capacity']);

    return !hasEventEnded(latest) &&
        latest['registrationOpen'] != false &&
        (capacity <= 0 || count(latest) < capacity);
  }

  // Production transaction, shared by the attendance dialog and unit tests.
  Future<void> _commitRemoteBooking({
    required String uid,
    required String id,
    required bool cancel,
    required String role,
  }) async {
    final db = _firestore;
    final ref = db.collection('events').doc(id);

    final booking = db
        .collection('byteChew')
        .doc(uid)
        .collection('eventBookings')
        .doc(id);

    await db.runTransaction((tx) async {
      final e = (await tx.get(ref)).data()!;
      final b = await tx.get(booking);

      if (b.exists != cancel) {
        throw StateError('Booking changed');
      }

      final eNorm = Map<String, dynamic>.from(e);

      if ((eNorm['visibility']?.toString().trim() ?? '').isEmpty) {
        eNorm['visibility'] = 'public';
      }

      final rawCount = eNorm['attendeeCount'];
      final rawCapacity = eNorm['capacity'];

      if (rawCount is! int ||
          rawCount < 0 ||
          rawCapacity is! int ||
          rawCapacity <= 0) {
        throw StateError('Invalid event count or capacity in Firestore');
      }

      final n = rawCount;
      final capacity = rawCapacity;

      final statusNorm = (eNorm['status'] ?? 'published')
          .toString()
          .trim()
          .toLowerCase();
      if (statusNorm != 'published' ||
          eNorm['cancelled'] == true ||
          eNorm['isCancelled'] == true) {
        throw StateError('This event is no longer available.');
      }

      if (!cancel &&
          (hasEventEnded(eNorm) ||
              !isAudienceAllowed(eNorm, role) ||
              statusNorm != 'published' ||
              eNorm['registrationOpen'] == false ||
              (capacity > 0 && n >= capacity))) {
        throw StateError('Registration unavailable');
      }

      if (cancel) {
        tx.delete(booking);
      } else {
        tx.set(booking, {
          'eventId': id,
          'bookedAt': FieldValue.serverTimestamp(),
        });
      }

      tx.update(ref, {'attendeeCount': n + (cancel ? -1 : 1)});
    });
  }

  @visibleForTesting
  Future<void> commitRemoteBookingForTesting({
    required String id,
    required bool cancel,
    required String role,
  }) {
    if (_firestoreOverride == null) {
      throw StateError('Remote booking tests require an injected database.');
    }
    return _commitRemoteBooking(uid: _uid, id: id, cancel: cancel, role: role);
  }

  Future<void> change(
    BuildContext context,
    Map<String, dynamic> event, {
    bool immediateCancellation = false,
  }) async {
    if (immediateCancellation && !booked(event)) {
      return;
    }
    if (_testRole != null && event['remote'] == true) {
      throw StateError('Test attendance cannot write remote events.');
    }

    final latest = current(event);

    final status = (latest['status'] ?? 'published')
        .toString()
        .trim()
        .toLowerCase();

    if (_cancelledEventIds.contains(event['id'].toString()) ||
        status == 'cancelled' ||
        status == 'canceled' ||
        latest['cancelled'] == true ||
        latest['isCancelled'] == true ||
        (event['remote'] == true && status != 'published')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This event is no longer available.')),
      );
      return;
    }
    final cancel = booked(event);
    final uid = _uid;
    final id = event['id'].toString();
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;

    final accepted = immediateCancellation
        ? true
        : await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              alignment: Alignment.center,
              backgroundColor: colors.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: colors.border),
              ),
              icon: Icon(
                cancel ? Icons.cancel_outlined : Icons.check_circle_outline,
                size: 48,
                color: cancel ? Colors.redAccent : scheme.primary,
              ),
              title: Text(
                cancel ? 'Cancel attendance?' : 'Confirm attendance?',
                textAlign: TextAlign.center,
              ),
              content: Text(
                cancel
                    ? 'Cancel your attendance for ${event['title']}?'
                    : 'Confirm your attendance for ${event['title']}?',
                textAlign: TextAlign.center,
              ),
              actionsAlignment: MainAxisAlignment.center,
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Undo'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: cancel
                        ? Colors.red.shade700
                        : scheme.primary,
                    foregroundColor: cancel ? Colors.white : scheme.onPrimary,
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(cancel ? 'Yes' : 'OK'),
                ),
              ],
            ),
          );

    if (accepted != true ||
        !context.mounted ||
        uid != _uid ||
        booked(event) != cancel) {
      return;
    }

    if (!cancel && !canBook(event)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registration is unavailable.')),
      );
      return;
    }

    if (event['remote'] == true) {
      try {
        await ConnectivityService.requireInternet();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ConnectivityService.message(e, 'Unable to connect.'),
              ),
            ),
          );
        }
        return;
      }
      if (!context.mounted || uid != _uid || booked(event) != cancel) return;
    }

    String role = 'public';

    if (!cancel) {
      try {
        if (_testRole != null) {
          role = _testRole;
        } else {
          final user = _auth.currentUser;

          if (user == null || user.uid != uid) {
            return;
          }

          final profile = await _firestore
              .collection('byteChew')
              .doc(uid)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 15));

          if (!context.mounted || uid != _uid || booked(event) != cancel) {
            return;
          }

          final rawRole = profile.data()?['role']?.toString().trim() ?? '';
          role = rawRole.isEmpty ? 'public' : rawRole;
        }

        final latestEvent = current(event);

        final rawVis =
            latestEvent['visibility']?.toString().trim().toLowerCase() ?? '';

        final effectiveVis = rawVis.isEmpty ? 'public' : rawVis;

        if (!isAudienceAllowed(latestEvent, role) || !canBook(event)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Not eligible (role: $role, visibility: $effectiveVis, open: ${latestEvent['registrationOpen']})',
              ),
            ),
          );

          return;
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ConnectivityService.message(
                  e,
                  'Unable to verify account eligibility.',
                ),
              ),
            ),
          );
        }

        return;
      }
    }

    if (event['remote'] == true) {
      try {
        await _commitRemoteBooking(
          uid: uid,
          id: id,
          cancel: cancel,
          role: role,
        );
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ConnectivityService.message(e, '$e'))),
          );
        }

        return;
      }
    } else if (cancel) {
      _ids.remove(id);
    } else {
      _ids.add(id);
    }

    if (cancel) {
      _alerts.remove(id);

      if (event['remote'] == true) {
        final reminderId = '${uid}_$id';

        if (_auth.currentUser?.uid == uid) {
          _remoteIds.remove(id);
          _bookedAt.remove(id);
          _savedReminderHistory.remove(id);
          _reminderSyncRevision++;
        }

        _reminderQueue = _reminderQueue.then((_) async {
          if (_supportsLocalNotifications) {
            try {
              await _notifications.cancelReminder(reminderId);

              _scheduledReminders.remove(reminderId);
            } catch (e) {
              debugPrint('Unable to cancel local reminder: $e');
            }
          }

          if (_auth.currentUser?.uid == uid && !_remoteIds.contains(id)) {
            await _removeBookingNotifications(uid, id);
          }
        });

        await _reminderQueue;

        if (_auth.currentUser?.uid == uid) {
          _syncReminders();
        }
      }
    }

    notifyListeners();

    if (!context.mounted) {
      return;
    }

    if (immediateCancellation) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Attendance cancelled.')));
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        alignment: Alignment.center,
        backgroundColor: colors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
        icon: Icon(
          cancel ? Icons.cancel : Icons.check_circle,
          color: cancel ? Colors.redAccent : scheme.primary,
          size: 48,
        ),
        title: Text(
          cancel
              ? 'You have cancelled your attendance'
              : 'Attendance Confirmed!',
          textAlign: TextAlign.center,
        ),
        content: Text(
          cancel
              ? 'You can book again anytime.'
              : 'You’re all set for ${event['title']}.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
