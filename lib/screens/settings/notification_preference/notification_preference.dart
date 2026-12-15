import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/services/local_notification_service.dart';
import 'package:event_tracking_app/services/attendance.dart';

class NotificationPreference extends StatefulWidget {
  const NotificationPreference({super.key});

  @override
  State<NotificationPreference> createState() => _NotificationPreferenceState();
}

class _NotificationPreferenceState extends State<NotificationPreference> {
  final _service = LocalNotificationService.instance;
  bool? _enabled;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final enabled = await _service.remindersEnabled();
      if (mounted) setState(() => _enabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load preferences.');
    }
  }

  Future<void> _change(bool enabled) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.setRemindersEnabled(enabled);
      Attendance.instance.refreshReminderPreferences();
      if (mounted) setState(() => _enabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to save preferences.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Preference')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_enabled == null && _error == null)
            const Center(child: CircularProgressIndicator()),
          if (_enabled != null)
            SwitchListTile(
              title: const Text('Event reminder alerts'),
              subtitle: const Text(
                'Receive local reminders seven days before booked events on this device.',
              ),
              value: _enabled!,
              onChanged: _busy ? null : _change,
            ),
          const ListTile(
            title: Text('Notification history'),
            subtitle: Text(
              'Reminders and event updates remain in your notification history even when local alerts are disabled.',
            ),
          ),
          const ListTile(
            title: Text('Android notification permission'),
            subtitle: Text(
              'Use Android Settings > Apps > ByteChew > Notifications to allow or block system alerts.',
            ),
          ),
          if (_error != null) Text(_error!),
        ],
      ),
    );
  }
}
