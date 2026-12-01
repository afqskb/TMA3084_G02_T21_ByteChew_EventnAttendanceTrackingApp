import 'package:material_ui/material_ui.dart';

String _eventDate(dynamic value) {
  final parsed = DateTime.tryParse(value.toString());
  if (parsed == null) return 'Date to be announced';
  final d = parsed.toUtc().add(const Duration(hours: 8));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} | ${d.hour % 12 == 0 ? 12 : d.hour % 12}.${two(d.minute)}${d.hour < 12 ? 'AM' : 'PM'}';
}

List<Widget> buildHomeEventCards(
  List<Map<String, dynamic>> events,
  Future<void> Function(Map<String, dynamic>, List<Color>) onOpen,
) {
  if (events.isEmpty) {
    return [
      const Padding(
        padding: EdgeInsets.all(32),
        child: Center(
          child: Text(
            'No matching events found',
            style: TextStyle(color: Colors.white),
          ),
        ),
      ),
    ];
  }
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
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x24ffffff),
              ),
            ),
          ),
          Positioned(
            right: 35,
            top: 14,
            child: Container(
              width: 70,
              height: 70,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x2affffff),
              ),
            ),
          ),
          const Center(
            child: Text(
              'Poster',
              style: TextStyle(color: Color(0xffe0e8ff), fontSize: 14),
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
          border: Border.all(color: const Color(0xff304d9e)),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff0c101c), Color(0xff05070d)],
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
              height: 65,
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
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _eventDate(e['date']),
                    style: const TextStyle(
                      color: Color(0xff82aaff),
                      fontSize: 14,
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
