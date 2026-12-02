import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/sample_events.dart';
import '../shared/app_themes.dart';

// Home currently uses local sample events, so bookings use the same data source.
class Attendance extends ChangeNotifier {
  Attendance._();
  static final instance = Attendance._();
  final Map<String, Set<String>> _bookings = {};
  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'guest';
  Set<String> get _ids => _bookings.putIfAbsent(_uid, () => <String>{});
  bool booked(Map<String, dynamic> event) =>
      _ids.contains(event['id'].toString());
  List<Map<String, dynamic>> get events => sampleEvents.where(booked).toList();
  int count(Map<String, dynamic> event) =>
      ((event['attendeeCount'] as num?)?.toInt() ?? 0) +
      _bookings.values
          .where((ids) => ids.contains(event['id'].toString()))
          .length;
  bool canBook(Map<String, dynamic> event) {
    final capacity = (event['capacity'] as num?)?.toInt() ?? 0;
    return event['registrationOpen'] != false &&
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
    if (cancel) {
      _ids.remove(id);
    } else {
      _ids.add(id);
    }
    notifyListeners();
    if (!context.mounted) return;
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
