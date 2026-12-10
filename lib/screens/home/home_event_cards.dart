import '../../services/attendance.dart';
import '../../services/event_expiry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

String _eventDate(dynamic value) {
  final parsed = parseEventDate(value);
  if (parsed == null) return 'Date to be announced';
  final d = parsed.toUtc().add(const Duration(hours: 8));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} | ${d.hour % 12 == 0 ? 12 : d.hour % 12}.${two(d.minute)}${d.hour < 12 ? 'AM' : 'PM'}';
}

List<Widget> buildHomeEventCards(
  BuildContext context,
  List<Map<String, dynamic>> events,
  Future<void> Function(Map<String, dynamic>, List<Color>) onOpen,
) {
  final scheme = Theme.of(context).colorScheme;
  final colors = context.appColors;

  if (events.isEmpty) {
    return [
      Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'No matching events found',
            style: TextStyle(color: scheme.onSurface),
          ),
        ),
      ),
    ];
  }

  // Brand-fixed poster placeholder gradients (same in both modes; the white
  // text/circles below sit on these saturated colors, so they stay legible).
  const palettes = [
    [Color(0xff6a8dff), Color(0xff1b3fbf)],
    [Color(0xff4aa3ff), Color(0xff2a55e8)],
    [Color(0xff7a6cff), Color(0xff1b3fbf)],
  ];

  return List.generate(events.length, (i) {
    final e = events[i];
    final poster = e['posterUrl']?.toString() ?? '';
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomCenter,
          colors: palettes[i % 3],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 38,
            bottom: 11,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .14),
              ),
            ),
          ),
          Positioned(
            right: 35,
            top: 14,
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .16),
              ),
            ),
          ),
          Center(
            child: Text(
              'Poster',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .9),
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      onTap: () async {
        await onOpen(e, palettes[i % 3]);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colors.border),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.cardTop, colors.cardBottom],
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SizedBox(
              height: 109,
              width: double.infinity,
              child: poster.isEmpty
                  ? placeholder
                  : Image.network(
                      poster,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
            SizedBox(
              height: 88,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      e['title'].toString().toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 18,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _eventDate(e['date']),
                    style: TextStyle(color: colors.accentText, fontSize: 14),
                  ),
                  Text(
                    '${Attendance.instance.count(e)} / ${e['capacity']} attendees',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  });
}
