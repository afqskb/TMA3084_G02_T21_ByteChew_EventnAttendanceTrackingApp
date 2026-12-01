import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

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
  static const muted = Color(0xffa6b9ef);
  Map<String, dynamic> get e => widget.event;
  int get count => (e['attendeeCount'] as num?)?.toInt() ?? 0;
  int get capacity => (e['capacity'] as num?)?.toInt() ?? 0;
  String get title => e['title']?.toString() ?? 'Event';
  String get venue => e['locationName']?.toString() ?? 'Venue to be announced';
  DateTime? get date =>
      (e['date'] is Timestamp
              ? (e['date'] as Timestamp).toDate()
              : DateTime.tryParse(e['date'].toString()))
          ?.toUtc()
          .add(const Duration(hours: 8));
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
      color: const Color(0xff090d18),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xff304d9e)),
    ),
    child: child,
  );
  Widget chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: const Color(0xff101b49),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xff304d9e)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: muted),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final poster = e['posterUrl']?.toString() ?? '';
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
      backgroundColor: const Color(0xff05060a),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xff111936), Color(0xff030408), Color(0xff17286c)],
            stops: [0, .52, 1],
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
                    const Text(
                      'Event Details',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.arrow_back,
                          color: Colors.white,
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
                      style: const TextStyle(
                        color: Colors.white,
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
                    const SizedBox(height: 18),
                    const Text(
                      'Description',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      e['description']?.toString() ??
                          'No description available',
                      style: const TextStyle(
                        color: muted,
                        fontSize: 15,
                        height: 1.6,
                      ),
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
                                  CustomPaint(painter: _MapSketch()),
                                  const Align(
                                    alignment: Alignment.topLeft,
                                    child: Text(
                                      'Map',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  const Center(
                                    child: Icon(
                                      Icons.location_on,
                                      color: Color(0xff6a8dff),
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
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                                const Icon(Icons.directions, color: muted),
                              ],
                            ),
                            const Align(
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
                          const Text(
                            'Contact details',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.phone_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  e['contactPhone']?.toString() ??
                                      'Not provided',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.email_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  e['contactEmail']?.toString() ??
                                      'Not provided',
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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
                                    const Text(
                                      'Audience',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      e['visibility'] == 'public'
                                          ? 'Open to public'
                                          : 'University only',
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Attendees',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    Text(
                                      '$count / ${capacity > 0 ? capacity : "—"}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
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
                              backgroundColor: const Color(0xff17286c),
                              color: const Color(0xff6a8dff),
                              minHeight: 6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xff263d89)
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
