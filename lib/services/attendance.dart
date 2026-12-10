import 'event_expiry.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../shared/app_themes.dart';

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

// Firestore events use transactions; sample events use local bookings.
class Attendance extends ChangeNotifier {
  Attendance._() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      _eventSub?.cancel();
      _bookingSub?.cancel();
      remoteEvents.clear();
      _remoteIds.clear();
      _lastSnapshots.clear();
      _alerts.clear();
      _broadcastAlerts.clear();
      _organiserAlerts.clear();
      if (user != null) {
        _eventSub = FirebaseFirestore.instance
            .collection('byteChew')
            .doc(user.uid)
            .snapshots()
            .asyncExpand((profile) {
              final role = (profile.data()?['role'] ?? 'public')
                  .toString()
                  .trim()
                  .toLowerCase();

              Query<Map<String, dynamic>> query = FirebaseFirestore.instance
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

              return query.snapshots();
            })
            .listen(
              _onEventsSnapshot,
              onError: (Object e) {
                debugPrint('Event loading error: $e');
              },
            );
        _bookingSub = FirebaseFirestore.instance
            .collection('byteChew')
            .doc(user.uid)
            .collection('eventBookings')
            .snapshots()
            .listen((snap) {
              _remoteIds.clear();
              for (final d in snap.docs) {
                _remoteIds.add(d.id.toString());
              }
              _reconcileBookedAlerts();
              notifyListeners();
            }, onError: (Object e) => debugPrint('$e'));
      }
      notifyListeners();
    });
  }

  StreamSubscription? _eventSub, _bookingSub;
  final List remoteEvents = [];
  final _remoteIds = <String>{};
  final _lastSnapshots = <String, Map>{};
  final _alerts = <String, EventNotificationItem>{};
  final _broadcastAlerts = <String, EventNotificationItem>{};
  final _organiserAlerts = <String, EventNotificationItem>{};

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
    final uid = FirebaseAuth.instance.currentUser?.uid;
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

    final prevDesc = (prev['description'] ?? '').toString().trim();
    final nextDesc = (latest['description'] ?? '').toString().trim();
    if (prevDesc != nextDesc && (prevDesc.isNotEmpty || nextDesc.isNotEmpty)) {
      changes.add(
        'description has been changed from "${prevDesc.isEmpty ? 'N/A' : prevDesc}" to "${nextDesc.isEmpty ? 'N/A' : nextDesc}"',
      );
    }

    if (changes.isEmpty) return null;
    return '${changes.join(' and ')} check it out';
  }

  void _onEventsSnapshot(QuerySnapshot snap) {
    final publishedEvents = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    for (final doc in snap.docs) {
      final idStr = doc.id.toString();
      final data = Map<String, dynamic>.from(doc.data() as Map);
      data['id'] = idStr;
      data['remote'] = true;
      seenIds.add(idStr);

      final statusNorm = (data['status'] ?? 'published')
          .toString()
          .trim()
          .toLowerCase();
      if (statusNorm == 'published') {
        publishedEvents.add(data);
      }
      _evaluateEventChange(idStr, data);
    }

    // Detect booked remote events that were deleted from Firestore.
    for (final id in _remoteIds) {
      if (!seenIds.contains(id) && _lastSnapshots.containsKey(id)) {
        final prev = Map.from(_lastSnapshots[id]!);
        prev['status'] = 'cancelled';
        _alerts[id] = EventNotificationItem(
          id: 'cancel_$id',
          event: prev,
          message: 'has been cancelled.',
          isUpdateAlert: true,
          timestamp: DateTime.now(),
        );
      }
    }

    remoteEvents
      ..clear()
      ..addAll(publishedEvents);
    _reconcileBookedAlerts();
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
    if (detailSummary != null) {
      _broadcastAlerts[id] = EventNotificationItem(
        id: 'broadcast_${id}_${latest['date'] ?? ''}_${latest['time'] ?? ''}_${_venueLabel(latest)}_${(latest['description'] ?? '').hashCode}',
        event: Map.from(latest),
        message: detailSummary,
        isUpdateAlert: true,
        timestamp: DateTime.now(),
        forOrganiser: _isOwnedByCurrentUser(latest),
      );
    }

    // Notify organiser if one of their events was changed (e.g., by an admin).
    if (fieldChanged && _isOwnedByCurrentUser(latest)) {
      _organiserAlerts[id] = EventNotificationItem(
        id: 'org_change_${id}_${latest['date'] ?? ''}_${latest['locationName'] ?? ''}_${latest['title'] ?? ''}_${latest['status'] ?? ''}',
        event: Map.from(latest),
        message: detailSummary ?? 'was updated.',
        isUpdateAlert: true,
        timestamp: DateTime.now(),
        forOrganiser: true,
      );
    }

    if (!_remoteIds.contains(id)) return;

    final status = (latest['status'] ?? '').toString().trim().toLowerCase();
    final isCancelled =
        status == 'cancelled' ||
        status == 'canceled' ||
        latest['cancelled'] == true ||
        latest['isCancelled'] == true;

    if (isCancelled) {
      _alerts[id] = EventNotificationItem(
        id: 'cancel_$id',
        event: Map.from(latest),
        message: 'has been cancelled.',
        isUpdateAlert: true,
        timestamp: DateTime.now(),
      );
      return;
    }

    if (fieldChanged) {
      _alerts[id] = EventNotificationItem(
        id: 'change_${id}_${latest['date'] ?? ''}_${latest['locationName'] ?? ''}_${latest['title'] ?? ''}',
        event: Map.from(latest),
        message: detailSummary ?? 'has been changed.',
        isUpdateAlert: true,
        timestamp: DateTime.now(),
      );
    }
  }

  void _reconcileBookedAlerts() {
    _alerts.removeWhere((id, _) => !_remoteIds.contains(id));
  }

  Map<String, dynamic> current(Map e) {
    final id = e['id'].toString();
    final alert = _alerts[id];
    if (alert != null) {
      return Map<String, dynamic>.from(alert.event);
    }
    final broadcast = _broadcastAlerts[id];
    if (broadcast != null) {
      return Map<String, dynamic>.from(broadcast.event);
    }
    final orgAlert = _organiserAlerts[id];
    if (orgAlert != null) {
      return Map<String, dynamic>.from(orgAlert.event);
    }
    for (final x in remoteEvents) {
      final xm = Map.from(x as Map);
      if (xm['id'].toString() == id) {
        return Map<String, dynamic>.from(xm);
      }
    }
    return Map<String, dynamic>.from(e);
  }

  static final instance = Attendance._();
  static const _oneWeek = Duration(days: 7);

  final _bookings = <String, Set<String>>{};
  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'guest';
  Set<String> get _ids => _bookings.putIfAbsent(_uid, () => <String>{});
  bool booked(Map event) => (event['remote'] == true ? _remoteIds : _ids)
      .contains(event['id'].toString());
  List get events =>
      [...remoteEvents].where((e) => booked(Map.from(e as Map))).toList();

  List get upcomingWeekReminders {
    final now = DateTime.now();
    return events.where((event) {
      final latest = current(Map.from(event as Map));
      if (hasEventEnded(latest)) return false;
      final start = parseEventDate(latest['date']);
      if (start == null) return false;
      final remaining = start.difference(now);
      return !remaining.isNegative && remaining <= _oneWeek;
    }).toList();
  }

  List get bookingAlerts {
    final byId = <String, EventNotificationItem>{};
    for (final entry in _broadcastAlerts.entries) {
      byId[entry.key] = entry.value;
    }
    for (final entry in _alerts.entries) {
      if (_remoteIds.contains(entry.key)) {
        byId[entry.key] = entry.value;
      }
    }
    return byId.values.toList();
  }

  List get organiserChangeAlerts => _organiserAlerts.values.toList();

  bool get hasNotifications =>
      upcomingWeekReminders.isNotEmpty ||
      bookingAlerts.isNotEmpty ||
      organiserChangeAlerts.isNotEmpty;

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
    if (status == 'cancelled' || status == 'canceled') return false;
    final capacity = _safeInt(latest['capacity']);
    return !hasEventEnded(latest) &&
        latest['registrationOpen'] != false &&
        (capacity <= 0 || count(latest) < capacity);
  }

  Future<void> change(BuildContext context, Map<String, dynamic> event) async {
    final cancel = booked(event);
    final uid = _uid;
    final id = event['id'].toString();
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final accepted = await showDialog<bool>(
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
              backgroundColor: cancel ? Colors.red.shade700 : scheme.primary,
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
    String role = 'public';
    if (!cancel) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null || user.uid != uid) {
          return;
        }
        final profile = await FirebaseFirestore.instance
            .collection('byteChew')
            .doc(uid)
            .get(const GetOptions(source: Source.server));
        if (!context.mounted || uid != _uid || booked(event) != cancel) {
          return;
        }
        final rawRole = profile.data()?['role']?.toString().trim() ?? '';
        role = rawRole.isEmpty ? 'public' : rawRole;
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
            const SnackBar(
              content: Text('Unable to verify account eligibility.'),
            ),
          );
        }
        return;
      }
    }
    if (event['remote'] == true) {
      try {
        final db = FirebaseFirestore.instance;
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
            tx.set(booking, {'eventId': id});
          }
          tx.update(ref, {'attendeeCount': n + (cancel ? -1 : 1)});
        });
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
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
    }
    notifyListeners();
    if (!context.mounted) {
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
