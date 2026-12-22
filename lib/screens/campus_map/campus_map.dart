import '../../services/event_expiry.dart';
import '../../services/attendance.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:event_tracking_app/shared/app_themes.dart';

import '../event_details/event_details.dart';

class CampusMap extends StatefulWidget {
  const CampusMap({super.key, required this.userRole, this.showTiles = true});

  final String userRole;
  final bool showTiles;
  @override
  State<CampusMap> createState() => _CampusMapState();
}

class _CampusMapState extends State<CampusMap> {
  static const center = LatLng(1.465, 110.428);
  final MapController _map = MapController();
  Timer? _timer;
  String? _selected;
  @override
  void initState() {
    super.initState();
    Attendance.instance.addListener(_refresh);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _refresh();
    });
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      if (_selected != null &&
          !Attendance.instance.activeEvents.any(
            (event) => event['id'].toString() == _selected && _available(event),
          )) {
        _selected = null;
      }
    });
  }

  @override
  void dispose() {
    Attendance.instance.removeListener(_refresh);
    _timer?.cancel();
    _map.dispose();
    super.dispose();
  }

  LatLng? _point(Map<String, dynamic> e) {
    final p = e['location'];
    if (p is GeoPoint) return LatLng(p.latitude, p.longitude);
    final a = e['latitude'], b = e['longitude'];
    if (a is num && b is num && a.abs() <= 90 && b.abs() <= 180) {
      return LatLng(a.toDouble(), b.toDouble());
    }
    return null;
  }

  bool _available(Map<String, dynamic> e) {
    final university = [
      'student',
      'organizer',
      'organiser',
      'staff',
      'admin',
    ].contains(widget.userRole.trim().toLowerCase());
    return (e['visibility'] == 'public' ||
            (e['visibility'] == 'university' && university)) &&
        _point(e) != null;
  }

  String _when(Map<String, dynamic> e) {
    final d = parseEventDate(e['date'])?.toUtc().add(const Duration(hours: 8));
    if (d == null) return 'Date to be announced';
    return '${d.day}/${d.month}/${d.year} · ${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  Future<void> _go(Map<String, dynamic> e) async {
    // Use the saved map point when available.
    final p = _point(e);
    final destination = p != null
        ? '${p.latitude},${p.longitude}'
        : '${e['locationName']}, UNIMAS, Kota Samarahan, Malaysia';
    try {
      if (await launchUrl(
        Uri.https('www.google.com', '/maps/dir/', {
          'api': '1',
          'destination': destination,
        }),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open Google Maps.')),
      );
    }
  }

  void _zoom(double delta) => _map.move(
    _map.camera.center,
    (_map.camera.zoom + delta).clamp(13.0, 19.0).toDouble(),
  );
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;

    final events = Attendance.instance.activeEvents.where(_available).toList();
    final groups = <LatLng, List<Map<String, dynamic>>>{};
    for (final e in events) {
      groups.putIfAbsent(_point(e)!, () => []).add(e);
    }
    Map<String, dynamic>? selected;
    for (final e in events) {
      if (e['id'].toString() == _selected) selected = e;
    }
    final current = selected;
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
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.arrow_back, color: scheme.onSurface),
                    ),
                    Expanded(
                      child: Text(
                        'Campus Map',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reset map',
                      onPressed: () => _map.move(center, 16),
                      icon: Icon(Icons.my_location, color: scheme.onSurface),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.border, width: 1.5),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(27),
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: _map,
                            options: MapOptions(
                              initialCenter: center,
                              initialZoom: 16,
                              minZoom: 13,
                              maxZoom: 19,
                              onTap: (_, _) => setState(() => _selected = null),
                            ),
                            children: [
                              if (widget.showTiles)
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName:
                                      'com.bytechew.event_tracking_app',
                                ),
                              MarkerLayer(
                                markers: groups.entries
                                    .map(
                                      (g) => Marker(
                                        point: g.key,
                                        width: 130,
                                        height: 78,
                                        alignment: Alignment.topCenter,
                                        child: GestureDetector(
                                          onTap: () => setState(
                                            () => _selected = g
                                                .value
                                                .first['id']
                                                .toString(),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: colors.panelAlt,
                                                  border: Border.all(
                                                    color: colors.accentText,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  g.value.length > 1
                                                      ? '${g.value.length} events'
                                                      : '${g.value.first['title']}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: scheme.onSurface,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Icon(
                                                Icons.location_on,
                                                size: 46,
                                                color: scheme.primary,
                                                shadows: [
                                                  Shadow(
                                                    color: scheme.surface,
                                                    blurRadius: 5,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              RichAttributionWidget(
                                attributions: [
                                  TextSourceAttribution(
                                    'OpenStreetMap contributors',
                                    onTap: () => launchUrl(
                                      Uri.parse(
                                        'https://www.openstreetmap.org/copyright',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Positioned(
                            right: 12,
                            bottom: 48,
                            child: Column(
                              children: [
                                _control(Icons.add, () => _zoom(1), 'Zoom in'),
                                const SizedBox(height: 8),
                                _control(
                                  Icons.remove,
                                  () => _zoom(-1),
                                  'Zoom out',
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: colors.panelAlt,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${events.length} mapped events',
                                style: TextStyle(
                                  color: scheme.onSurface,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (current != null)
                Flexible(
                  flex: 1,
                  child: _popup(current, groups[_point(current)] ?? [current]),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _control(IconData icon, VoidCallback action, String tooltip) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: context.appColors.panelAlt,
      shape: CircleBorder(side: BorderSide(color: scheme.primary)),
      child: IconButton(
        onPressed: action,
        tooltip: tooltip,
        icon: Icon(icon, color: scheme.onSurface),
      ),
    );
  }

  Widget _popup(Map<String, dynamic> e, List<Map<String, dynamic>> sameVenue) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final muted = scheme.onSurfaceVariant;

    // Brand-fixed poster placeholder (white text on saturated gradient).
    const posterLabel = Center(
      child: Text('Poster', style: TextStyle(color: Colors.white)),
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.panelAlt, colors.panel],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
        border: Border(top: BorderSide(color: scheme.primary)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 60,
                height: 5,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Row(
              children: [
                const Spacer(),
                IconButton(
                  onPressed: () => setState(() => _selected = null),
                  icon: Icon(Icons.close, color: scheme.onSurface),
                ),
              ],
            ),
            if (sameVenue.length > 1)
              Wrap(
                spacing: 6,
                children: sameVenue
                    .map(
                      (v) => ChoiceChip(
                        label: Text('${v['title']}'),
                        selected: v['id'] == e['id'],
                        onSelected: (_) =>
                            setState(() => _selected = v['id'].toString()),
                      ),
                    )
                    .toList(),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(
                      colors: [Color(0xffeb72c9), Color(0xff7655fa)],
                    ),
                  ),
                  child: (e['posterUrl']?.toString().isNotEmpty ?? false)
                      ? Image.network(
                          e['posterUrl'].toString(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, error, stack) => posterLabel,
                        )
                      : posterLabel,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e['title']}'.toUpperCase(),
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(_when(e), style: TextStyle(color: muted)),
                      Text(
                        '${e['locationName']}',
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.panelAlt,
                          border: Border.all(color: colors.accentText),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          e['visibility'] == 'public'
                              ? 'Public'
                              : 'University only',
                          style: TextStyle(color: muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Description',
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${e['description']}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, height: 1.5),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  minimumSize: const Size(0, 52),
                ),
                onPressed: () => _go(e),
                child: const Text('Go'),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EventDetails(event: e)),
                ),
                child: Text(
                  'View Event Details',
                  style: TextStyle(color: muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
