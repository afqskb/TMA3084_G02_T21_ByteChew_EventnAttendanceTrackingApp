import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _notificationsStream;
  late final String? _notificationUid;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();

    _notificationUid = FirebaseAuth.instance.currentUser?.uid;

    _notificationsStream = Attendance.instance.notificationsStream;

    Attendance.instance.addListener(_attendanceChanged);
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _attendanceChanged(),
    );
  }

  void _attendanceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    Attendance.instance.removeListener(_attendanceChanged);
    super.dispose();
  }

  String _countdownMessage(DateTime? start, String fallback) {
    if (start == null) return fallback;
    final remaining = start.difference(DateTime.now());
    if (remaining <= Duration.zero) return 'Your event has started!';
    final seconds = remaining.inMilliseconds / 1000;
    if (seconds >= 86400) {
      final days = (seconds / 86400).ceil();
      return '$days ${days == 1 ? 'day' : 'days'} until your event starts!';
    }
    if (seconds >= 3600) {
      final hours = (seconds / 3600).floor();
      return '$hours ${hours == 1 ? 'hour' : 'hours'} until your event starts!';
    }
    final minutes = (seconds / 60).ceil();
    return '$minutes ${minutes == 1 ? 'minute' : 'minutes'} until your event starts!';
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

  DateTime? _getTimestamp(dynamic raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }

    if (raw is DateTime) {
      return raw;
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_notificationUid == null ||
        FirebaseAuth.instance.currentUser?.uid != _notificationUid) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;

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
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _notificationsStream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Unable to load notifications. Please try again.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      );
                    }

                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return Center(
                        child: CircularProgressIndicator(color: scheme.primary),
                      );
                    }

                    final entries = <_NotificationEntry>[];

                    for (final doc in snapshot.data?.docs ?? []) {
                      final data = doc.data();

                      final rawEvent = data['event'];

                      if (rawEvent is! Map) continue;

                      final event = Map<String, dynamic>.from(rawEvent);

                      event['id'] ??= data['eventId'];

                      if (!Attendance.instance.shouldShowNotification(
                        doc.id,
                        data,
                      )) {
                        continue;
                      }

                      entries.add(
                        _NotificationEntry(
                          key: doc.id,
                          event: doc.id.startsWith('fr17_reminder_')
                              ? Attendance.instance.current(event)
                              : event,
                          message: data['message']?.toString() ?? '',
                          isUpdateAlert: data['isUpdateAlert'] == true,
                          timestamp: _getTimestamp(data['timestamp']),
                          isRead: data['isRead'] == true,
                        ),
                      );
                    }

                    final newItems = entries
                        .where((item) => !item.isRead)
                        .toList();

                    final earlierItems = entries
                        .where((item) => item.isRead)
                        .toList();

                    if (entries.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No notifications right now. You will see reminders and event updates here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      );
                    }

                    return ListView(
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
                            _notificationCard(context, item),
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
                            _notificationCard(context, item),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notificationCard(BuildContext context, _NotificationEntry item) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final showDot = !item.isRead;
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
              if (_notificationUid == null ||
                  FirebaseAuth.instance.currentUser?.uid != _notificationUid) {
                return;
              }
              if (!item.isRead) {
                final success = await Attendance.instance.markNotificationRead(
                  item.key,
                );

                if (!context.mounted) return;

                if (!success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Unable to mark notification as read. Please try again.',
                      ),
                    ),
                  );

                  return;
                }
              }

              if (!context.mounted ||
                  FirebaseAuth.instance.currentUser?.uid != _notificationUid) {
                return;
              }

              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => EventDetails(
                    event: Attendance.instance.current(item.event),
                  ),
                ),
              );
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
                              _relativeFrom(
                                item.timestamp,
                                fallbackStart: start,
                              ),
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
                          item.key.startsWith('fr17_reminder_')
                              ? _countdownMessage(start, item.message)
                              : item.message,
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
    required this.isRead,
  });

  final String key;
  final Map<String, dynamic> event;
  final String message;
  final bool isUpdateAlert;
  final DateTime? timestamp;
  final bool isRead;
}
