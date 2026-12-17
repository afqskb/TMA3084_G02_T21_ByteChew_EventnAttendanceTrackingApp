import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

import '../../services/attendance.dart';
import '../event_details/event_details.dart';

class EventJoined extends StatefulWidget {
  const EventJoined({super.key});

  @override
  State<EventJoined> createState() => _EventJoinedState();
}

class _EventJoinedState extends State<EventJoined> {
  final _pending = <String>{};

  Future<void> _cancel(Map<String, dynamic> event) async {
    final id = event['id'].toString();
    if (_pending.contains(id)) return;
    setState(() => _pending.add(id));
    try {
      await Attendance.instance.change(
        context,
        event,
        immediateCancellation: true,
      );
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
                      'Booked Events',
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
                          size: 30,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: Attendance.instance,
                  builder: (context, _) {
                    final events = Attendance.instance.events;
                    if (events.isEmpty) {
                      return Center(
                        child: Text(
                          'No booked events yet.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                      itemCount: events.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final raw = events[index];
                        final event = Map<String, dynamic>.from(
                          Attendance.instance.current(raw as Map),
                        );
                        final poster = event['posterUrl']?.toString() ?? '';
                        final rawDate = event['date'];
                        final parsed = rawDate is Timestamp
                            ? rawDate.toDate()
                            : DateTime.tryParse(rawDate?.toString() ?? '');
                        final date = parsed?.toUtc().add(
                          const Duration(hours: 8),
                        );
                        final dateText = date == null
                            ? 'Date TBA'
                            : '${date.day}.${date.month}.${date.year} • ${date.hour % 12 == 0 ? 12 : date.hour % 12}:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'AM' : 'PM'}';
                        final venue =
                            event['locationName']?.toString() ?? 'Venue TBA';

                        final busy = _pending.contains(event['id'].toString());
                        return Material(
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
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(24),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            EventDetails(event: event),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: SizedBox(
                                            width: 88,
                                            height: 88,
                                            child: poster.isEmpty
                                                ? Container(
                                                    color: colors.panelAlt,
                                                    child: Icon(
                                                      Icons.event,
                                                      color: colors.accentText,
                                                    ),
                                                  )
                                                : Image.network(
                                                    poster,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) =>
                                                        Container(
                                                          color:
                                                              colors.panelAlt,
                                                          child: Icon(
                                                            Icons.event,
                                                            color: colors
                                                                .accentText,
                                                          ),
                                                        ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                event['title']?.toString() ??
                                                    'Event',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: scheme.onSurface,
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                dateText,
                                                style: TextStyle(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                venue,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.panelAlt,
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  border: Border.all(
                                                    color: colors.accentText,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Confirmed',
                                                  style: TextStyle(
                                                    color: colors.accentText,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(color: colors.border),
                                  SizedBox(
                                    height: 44,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: scheme.onSurface,
                                        side: const BorderSide(
                                          color: Colors.redAccent,
                                          width: 1.5,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                        ),
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => _cancel(event),
                                      child: Text(
                                        busy
                                            ? 'Cancelling...'
                                            : 'Cancel Attendance',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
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
}
