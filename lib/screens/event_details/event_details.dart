import '../../services/attendance.dart';
import '../../services/event_expiry.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:event_tracking_app/shared/app_themes.dart';

class EventDetails extends StatefulWidget {
  const EventDetails({
    super.key,
    required this.event,
    this.posterColors = const [Color(0xff6a8dff), Color(0xff1b3fbf)],
  });
  final Map<String, dynamic> event;
  final List<Color> posterColors;
  @override
  State<EventDetails> createState() => _EventDetailsState();
}

class _EventDetailsState extends State<EventDetails> {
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

  Color get muted => Theme.of(context).colorScheme.onSurfaceVariant;
  Color get onSurface => Theme.of(context).colorScheme.onSurface;
  Map<String, dynamic> get e => Attendance.instance.current(widget.event);
  int get count => Attendance.instance.count(e);
  int get capacity {
    final value = e['capacity'];

    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String get title => e['title']?.toString() ?? 'Event';
  String get venue => e['locationName']?.toString() ?? 'Venue to be announced';
  DateTime? get date =>
      parseEventDate(e['date'])?.toUtc().add(const Duration(hours: 8));
  String get day {
    final d = date;
    return d == null
        ? 'Date TBA'
        : '${d.day} ${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][d.month - 1]} ${d.year}';
  }

  String get time {
    final d = date;
    return d == null
        ? 'Time TBA'
        : '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Future<void> directions() async {
    final point = e['location'];
    final destination = point is GeoPoint
        ? '${point.latitude},${point.longitude}'
        : '$venue, Universiti Malaysia Sarawak, Kota Samarahan, Malaysia';
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': destination,
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      /* Show a useful failure message below. */
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open Google Maps.')),
      );
    }
  }

  Widget panel(Widget child) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.appColors.panel,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.appColors.border),
    ),
    child: child,
  );
  Widget chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: context.appColors.panelAlt,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.appColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: muted),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(color: onSurface, fontSize: 13)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;
    final currentEvent = e;
    final eventStatus = (currentEvent['status'] ?? 'published')
        .toString()
        .trim()
        .toLowerCase();

    final isCancelled =
        eventStatus == 'cancelled' ||
        eventStatus == 'canceled' ||
        currentEvent['cancelled'] == true ||
        currentEvent['isCancelled'] == true;

    final isUnavailable =
        currentEvent['remote'] == true &&
        !Attendance.instance.remoteEvents.any(
          (event) => event['id'].toString() == currentEvent['id'].toString(),
        );
    final poster = currentEvent['posterUrl']?.toString() ?? '';

    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: widget.posterColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 6,
            top: -12,
            child: CircleAvatar(
              radius: 70,
              backgroundColor: Colors.white.withValues(alpha: .14),
            ),
          ),
          Positioned(
            left: 10,
            bottom: -12,
            child: CircleAvatar(
              radius: 46,
              backgroundColor: Colors.white.withValues(alpha: .14),
            ),
          ),
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.image_outlined, color: Colors.white),
                SizedBox(height: 8),
                Text('Event poster', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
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
                      'Event Details',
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
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: SizedBox(
                        height: 184,
                        child: poster.isEmpty
                            ? placeholder
                            : Image.network(
                                poster,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => placeholder,
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title.toUpperCase(),
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        chip(Icons.calendar_today_outlined, day),
                        chip(Icons.access_time, time),
                      ],
                    ),
                    const SizedBox(height: 12),
                    panel(
                      Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Audience',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      currentEvent['visibility'] == 'public'
                                          ? 'Open to public'
                                          : 'Student only',
                                      style: TextStyle(color: scheme.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Attendees',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      '$count / ${capacity > 0 ? capacity : "—"}',
                                      style: TextStyle(color: scheme.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: LinearProgressIndicator(
                              value: capacity > 0
                                  ? (count / capacity)
                                        .clamp(0.0, 1.0)
                                        .toDouble()
                                  : 0,
                              backgroundColor: colors.panelAlt,
                              color: scheme.primary,
                              minHeight: 6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Description',
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      currentEvent['description']?.toString() ??
                          'No description available',
                      style: TextStyle(color: muted, fontSize: 15, height: 1.6),
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: directions,
                      borderRadius: BorderRadius.circular(20),
                      child: panel(
                        Column(
                          children: [
                            SizedBox(
                              height: 86,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CustomPaint(
                                    painter: _MapSketch(colors.border),
                                  ),
                                  Align(
                                    alignment: Alignment.topLeft,
                                    child: Text(
                                      'Map',
                                      style: TextStyle(color: scheme.onSurface),
                                    ),
                                  ),
                                  Center(
                                    child: Icon(
                                      Icons.location_on,
                                      color: scheme.primary,
                                      size: 44,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    venue,
                                    style: TextStyle(color: scheme.onSurface),
                                  ),
                                ),
                                Icon(Icons.directions, color: muted),
                              ],
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Open Google Maps for directions',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Contact details',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(Icons.phone_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  currentEvent['contactPhone']?.toString() ??
                                      'Not provided',
                                  style: TextStyle(color: scheme.onSurface),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(Icons.email_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  currentEvent['contactEmail']?.toString() ??
                                      'Not provided',
                                  style: TextStyle(color: scheme.onSurface),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Attendance.instance.booked(currentEvent)
                          ? Colors.red.shade700
                          : const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                    ),
                    onPressed:
                        !isCancelled &&
                            !isUnavailable &&
                            (Attendance.instance.booked(currentEvent) ||
                                Attendance.instance.canBook(currentEvent))
                        ? () =>
                              Attendance.instance.change(context, currentEvent)
                        : null,
                    child: Text(
                      isCancelled
                          ? 'Event Cancelled'
                          : isUnavailable
                          ? 'Event Unavailable'
                          : Attendance.instance.booked(currentEvent)
                          ? 'Cancel Attendance'
                          : 'Confirm Attendance',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapSketch extends CustomPainter {
  const _MapSketch(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 5;
    canvas.drawLine(
      Offset(0, size.height * .8),
      Offset(size.width, size.height * .25),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .3, 0),
      Offset(size.width * .22, size.height),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .8, 0),
      Offset(size.width * .87, size.height),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _MapSketch oldDelegate) =>
      oldDelegate.color != color;
}
