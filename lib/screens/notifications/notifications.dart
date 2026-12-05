import 'package:material_ui/material_ui.dart';

import '../../services/attendance.dart';
import '../../services/event_expiry.dart';
import '../../shared/app_themes.dart';
import '../event_details/event_details.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _readKeys = <String>{};

  @override
  void initState() {
    super.initState();
    Attendance.instance.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Attendance.instance.removeListener(_refresh);
    super.dispose();
  }

  String _relativeFrom(DateTime? time, {DateTime? fallbackStart}) {
    if (time != null) {
      final diff = DateTime.now().difference(time);
      if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays == 1) return 'Yesterday';
      return '${diff.inDays}d ago';
    }
    if (fallbackStart == null) return 'Upcoming';
    final reminderTime = fallbackStart.subtract(const Duration(days: 7));
    final diff = DateTime.now().difference(reminderTime);
    if (diff.isNegative) {
      final untilStart = fallbackStart.difference(DateTime.now());
      if (untilStart.inDays >= 1) return 'In ${untilStart.inDays}d';
      if (untilStart.inHours >= 1) return 'In ${untilStart.inHours}h';
      return 'Soon';
    }
    if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  bool _isNew(DateTime? time, {DateTime? fallbackStart}) {
    if (time != null) {
      return DateTime.now().difference(time).inHours < 24;
    }
    if (fallbackStart == null) return true;
    final reminderTime = fallbackStart.subtract(const Duration(days: 7));
    final diff = DateTime.now().difference(reminderTime);
    return diff.isNegative || diff.inHours < 24;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;

    final entries = <_NotificationEntry>[];
    for (final rawAlert in Attendance.instance.bookingAlerts) {
      final alert = rawAlert as EventNotificationItem;
      entries.add(
        _NotificationEntry(
          key: alert.id,
          event: Map<String, dynamic>.from(alert.event),
          message: alert.message,
          isUpdateAlert: true,
          timestamp: alert.timestamp,
        ),
      );
    }
    for (final rawAlert in Attendance.instance.organiserChangeAlerts) {
      final alert = rawAlert as EventNotificationItem;
      entries.add(
        _NotificationEntry(
          key: alert.id,
          event: Map<String, dynamic>.from(alert.event),
          message: alert.message,
          isUpdateAlert: true,
          timestamp: alert.timestamp,
        ),
      );
    }
    for (final raw in Attendance.instance.upcomingWeekReminders) {
      final event = Map<String, dynamic>.from(raw as Map);
      entries.add(
        _NotificationEntry(
          key: 'reminder_${event['id']}',
          event: Attendance.instance.current(event),
          message: 'will happen soon!',
          isUpdateAlert: false,
          timestamp: null,
        ),
      );
    }

    final newItems = <_NotificationEntry>[];
    final earlierItems = <_NotificationEntry>[];
    for (final item in entries) {
      if (_isNew(item.timestamp, fallbackStart: parseEventDate(item.event['date']))) {
        newItems.add(item);
      } else {
        earlierItems.add(item);
      }
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
            stops: const [0, .52, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      'Notifications',
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          Icons.arrow_back,
                          color: scheme.onSurface,
                          size: 28,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No notifications right now. You will see reminders and event updates here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        children: [
                          if (newItems.isNotEmpty) ...[
                            Text(
                              'New',
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final item in newItems)
                              _notificationCard(context, item, unread: true),
                            const SizedBox(height: 16),
                          ],
                          if (earlierItems.isNotEmpty) ...[
                            Text(
                              'Earlier',
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final item in earlierItems)
                              _notificationCard(context, item, unread: false),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notificationCard(
    BuildContext context,
    _NotificationEntry item, {
    required bool unread,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final showDot = unread && !_readKeys.contains(item.key);
    final start = parseEventDate(item.event['date']);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.border),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [colors.cardTop, colors.cardBottom],
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () async {
              setState(() => _readKeys.add(item.key));
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => EventDetails(
                    event: Attendance.instance.current(item.event),
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.panelAlt,
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      item.isUpdateAlert ? Icons.info_outline : Icons.schedule,
                      color: colors.accentText,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'ByteChew',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              _relativeFrom(item.timestamp, fallbackStart: start),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.event['title'] ?? ''}'.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.message,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showDot) ...[
                    const SizedBox(width: 10),
                    CircleAvatar(
                      radius: 5,
                      backgroundColor: colors.accentStart,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationEntry {
  const _NotificationEntry({
    required this.key,
    required this.event,
    required this.message,
    required this.isUpdateAlert,
    required this.timestamp,
  });

  final String key;
  final Map<String, dynamic> event;
  final String message;
  final bool isUpdateAlert;
  final DateTime? timestamp;
}