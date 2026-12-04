import 'event_expiry.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/sample_events.dart';
import '../shared/app_themes.dart';

// Firestore events use transactions; sample events use local bookings.
class Attendance extends ChangeNotifier {
  Attendance._() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      _eventSub?.cancel();
      _bookingSub?.cancel();
      remoteEvents.clear();
      _remoteIds.clear();
      if (user != null) {
        _eventSub = FirebaseFirestore.instance
            .collection('events')
            .where('status', isEqualTo: 'published')
            .snapshots()
            .listen((snap) {
              remoteEvents
                ..clear()
                ..addAll(
                  snap.docs.map(
                    (d) => {...d.data(), 'id': d.id, 'remote': true},
                  ),
                );
              notifyListeners();
            }, onError: (Object e) => debugPrint('$e'));
        _bookingSub = FirebaseFirestore.instance
            .collection('byteChew')
            .doc(user.uid)
            .collection('eventBookings')
            .snapshots()
            .listen((snap) {
              _remoteIds
                ..clear()
                ..addAll(snap.docs.map((d) => d.id));
              notifyListeners();
            }, onError: (Object e) => debugPrint('$e'));
      }
      notifyListeners();
    });
  }
  StreamSubscription? _eventSub, _bookingSub;
  final List<Map<String, dynamic>> remoteEvents = [];
  final Set<String> _remoteIds = {};
  Map<String, dynamic> current(Map<String, dynamic> e) =>
      remoteEvents.firstWhere((x) => x['id'] == e['id'], orElse: () => e);

  static final instance = Attendance._();

  final Map<String, Set<String>> _bookings = {};
  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'guest';
  Set<String> get _ids => _bookings.putIfAbsent(_uid, () => <String>{});
  bool booked(Map<String, dynamic> event) =>
      (event['remote'] == true ? _remoteIds : _ids).contains(
        event['id'].toString(),
      );
  List<Map<String, dynamic>> get events =>
      [...sampleEvents, ...remoteEvents].where(booked).toList();
  int count(Map<String, dynamic> event) => event['remote'] == true
      ? ((current(event)['attendeeCount'] as num?)?.toInt() ?? 0)
      : ((event['attendeeCount'] as num?)?.toInt() ?? 0) +
            _bookings.values
                .where((ids) => ids.contains(event['id'].toString()))
                .length;
  bool isAudienceAllowed(Map<String, dynamic> event, String role) {
    if (event['visibility'] == 'public') {
      return [
        'public',
        'student',
        'organizer',
        'admin',
        'staff',
      ].contains(role);
    }
    return event['visibility'] == 'university' &&
        ['student', 'organizer'].contains(role);
  }

  bool canBook(Map<String, dynamic> event) {
    if (event['remote'] == true &&
        !remoteEvents.any((e) => e['id'] == event['id'])) {
      return false;
    }
    event = current(event);
    final capacity = (event['capacity'] as num?)?.toInt() ?? 0;
    return !hasEventEnded(event) &&
        event['registrationOpen'] != false &&
        (capacity <= 0 || count(event) < capacity);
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
    String role = '';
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
        role = profile.data()?['role']?.toString() ?? '';
        if (!isAudienceAllowed(current(event), role) || !canBook(event)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Your account is not eligible or registration is unavailable.',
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
          final n = (e['attendeeCount'] as num).toInt();
          if (!cancel &&
              (hasEventEnded(e) ||
                  !isAudienceAllowed(e, role) ||
                  e['status'] != 'published' ||
                  e['registrationOpen'] != true ||
                  n >= (e['capacity'] as num))) {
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
