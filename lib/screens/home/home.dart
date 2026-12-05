import 'dart:async';

import '../../services/event_expiry.dart';
import '../../services/attendance.dart';
import 'home_sidebar.dart';
import 'home_event_cards.dart';
import '../event_details/event_details.dart';
import '../notifications/notifications.dart';

import 'package:event_tracking_app/services/auth.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

import '../../services/ai_search.dart';
import '../../data/sample_events.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

Map<String, dynamic> _asEventMap(dynamic raw) {
  if (raw is Map) {
    return Map.castFrom(raw);
  }
  return {};
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Timer? _expiryTimer;
  final AuthService _auth = AuthService();
  final TextEditingController _searchController = TextEditingController();

  final AISearchService _ai = AISearchService();
  bool _isSearching = false;
  List? _results;
  String? _searchError;
  String? _searchNotice;
  String _userRole = 'guest';

  bool get _universityAccess =>
      ['student', 'organizer', 'organiser', 'admin', 'staff']
          .contains(_userRole.trim().toLowerCase());

  List get _visibleEvents => [...sampleEvents, ...Attendance.instance.remoteEvents]
      .where((raw) {
        final e = _asEventMap(raw);
        final status =
            (e['status'] ?? 'published').toString().trim().toLowerCase();
        final vis =
            (e['visibility'] ?? 'public').toString().trim().toLowerCase();
        return status == 'published' &&
            !hasEventEnded(e) &&
            (vis == 'public' || (vis == 'university' && _universityAccess));
      })
      .toList();

  Future<void> _performAISearch() async {
    if (_isSearching || _roleLoading) return;
    FocusScope.of(context).unfocus();
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _results = null;
        _searchError = null;
        _searchNotice = null;
      });
      return;
    }
    setState(() {
      _isSearching = true;
      _searchError = null;
      _searchNotice = null;
    });
    try {
      final result = await _ai.searchEventsWithMeta(
        query: query,
        events: _visibleEvents,
        userRole: _userRole,
      ) as AISearchResult;
      if (!mounted) return;
      setState(() {
        _results = result.events;
        _searchNotice = result.notice;
      });
    } catch (e) {
      debugPrint('AI search: $e');
      if (!mounted) return;
      setState(() {
        _results = null;
        _searchNotice = null;
        _searchError = 'AI search failed. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _clearSearch() {
    setState(() {
      _searchController.clear();
      _results = null;
      _searchError = null;
      _searchNotice = null;
    });
  }

  bool _roleLoading = true;

  Future<String> _getUserRole() async {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return 'guest';
    }

    final document = await FirebaseFirestore.instance
        .collection('byteChew')
        .doc(currentUser.uid)
        .get();

    if (!document.exists) {
      return 'guest';
    }

    final data = document.data();
    return (data?['role'] as String? ?? 'guest').trim();
  }

  @override
  void initState() {
    super.initState();
    _expiryTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        setState(() {});
      }
    });
    Attendance.instance.addListener(_attendanceChanged);
    _getUserRole()
        .then((role) {
          if (mounted) {
            setState(() {
              _userRole = role;
              _roleLoading = false;
            });
          }
        })
        .catchError((Object error) {
          debugPrint('Role lookup: $error');
          if (mounted) {
            setState(() {
              _userRole = 'guest';
              _roleLoading = false;
            });
          }
        });
  }

  void _attendanceChanged() {
    if (mounted) setState(() {});
  }

  final _categories = const [
    'All Events',
    'Cultural',
    'Technology',
    'Music',
    'Academic',
    'Sports',
    'Social',
    'Workshop',
  ];

  String _selectedCategory = 'All Events';

  DateTimeRange? _dateRange;

  DateTime? _malaysiaDate(dynamic value) {
    final parsed = value is Timestamp
        ? value.toDate()
        : DateTime.tryParse(value.toString());
    if (parsed == null) return null;
    final local = parsed.toUtc().add(const Duration(hours: 8));
    return DateTime(local.year, local.month, local.day);
  }

  bool _matchesDate(Map event) {
    final range = _dateRange;
    if (range == null) return true;
    final date = _malaysiaDate(event['date']);
    return date != null &&
        !date.isBefore(range.start) &&
        !date.isAfter(range.end);
  }

  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _dateRange,
      helpText: 'Filter events by date',
    );
    if (mounted && range != null) setState(() => _dateRange = range);
  }

  String _filterDateLabel(DateTime date) =>
      '${date.day}/${date.month}/${date.year}';

  Widget _buildDateFilter() {
    final range = _dateRange;
    final colors = context.appColors;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _pickDateRange,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              range == null
                  ? 'All dates'
                  : '${_filterDateLabel(range.start)} – ${_filterDateLabel(range.end)}',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.accentText,
              backgroundColor: colors.panel,
              side: BorderSide(color: colors.border),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            ),
          ),
        ),
        if (range != null || _selectedCategory != 'All Events')
          IconButton(
            tooltip: 'Reset date and category filters',
            onPressed: () => setState(() {
              _dateRange = null;
              _selectedCategory = 'All Events';
            }),
            icon: Icon(Icons.filter_alt_off, color: colors.accentText),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    Attendance.instance.removeListener(_attendanceChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;
    final hasNotifications = Attendance.instance.hasNotifications;

    return Scaffold(
      drawer: HomeSidebar(
        userRole: _userRole,
        auth: _auth,
        homeContext: context,
      ),
      drawerScrimColor: scheme.scrim.withValues(alpha: .6),
      extendBodyBehindAppBar: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        toolbarHeight: 64,
        leadingWidth: 86,
        leading: Builder(
          builder: (context) => IconButton(
            tooltip: 'Open menu',
            icon: const Icon(Icons.menu, size: 36),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        centerTitle: true,
        title: const Text(
          'ByteChew',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.normal),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.panelAlt,
                border: Border.all(color: colors.accentEnd),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.notifications_outlined, size: 26),
                  if (hasNotifications)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: CircleAvatar(
                        radius: 4,
                        backgroundColor: colors.accentStart,
                      ),
                    ),
                ],
              ),
            ),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationsScreen(),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),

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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 76, 24, 50),
            children: [
              Container(
                height: 84,
                padding: const EdgeInsets.fromLTRB(19, 8, 14, 8),
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.accentEnd),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: TextField(
                        controller: _searchController,
                        enabled: !_isSearching,
                        onChanged: (_) => setState(() {
                          _results = null;
                          _searchError = null;
                          _searchNotice = null;
                        }),
                        onSubmitted: (_) => _performAISearch(),
                        textInputAction: TextInputAction.search,
                        style: TextStyle(color: scheme.onSurface, fontSize: 16),
                        decoration: InputDecoration(
                          hintText: 'What events are you looking for?',
                          hintStyle: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 16,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      bottom: 4,
                      child: Container(
                        width: 62,
                        height: 26,
                        decoration: BoxDecoration(
                          color: colors.panelAlt,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 14,
                              color: colors.accentText,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'AI',
                              style: TextStyle(
                                color: colors.accentText,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_searchController.text.isNotEmpty && !_isSearching)
                      Positioned(
                        right: 44,
                        bottom: 0,
                        child: IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clearSearch,
                          icon: Icon(
                            Icons.close,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Positioned(
                      right: 0,
                      bottom: 3,
                      child: SizedBox(
                        width: 38,
                        height: 38,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [colors.accentStart, colors.accentEnd],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            tooltip: 'AI search and sorting',
                            onPressed: _isSearching || _roleLoading
                                ? null
                                : _performAISearch,
                            icon: _isSearching
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.onAccent,
                                    ),
                                  )
                                : Icon(
                                    Icons.arrow_upward,
                                    size: 28,
                                    color: colors.onAccent,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _categories.map((category) {
                    final selected = _selectedCategory == category;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _selectedCategory = category),
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            color: colors.panel,
                            gradient: selected
                                ? LinearGradient(
                                    colors: [
                                      colors.accentStart,
                                      colors.accentEnd,
                                    ],
                                  )
                                : null,
                            border: Border.all(color: colors.border),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(
                              fontSize: 14,
                              color: selected
                                  ? colors.onAccent
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              _buildDateFilter(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    _isSearching
                        ? 'AI is sorting events...'
                        : _results != null
                        ? 'Sorted by: AI search'
                        : 'Sorted by: your interests',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              if (_searchNotice != null) ...[
                const SizedBox(height: 6),
                Text(
                  _searchNotice!,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
              const SizedBox(height: 10),
              if (_searchError != null)
                Text(_searchError!, style: TextStyle(color: scheme.error)),
              if (_roleLoading)
                const Center(child: CircularProgressIndicator())
              else
                ..._buildEvents(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildEvents() {
    final visible = _visibleEvents;
    final allowedIds = [];
    for (final raw in visible) {
      if (raw is Map) {
        allowedIds.add(raw['id'].toString());
      }
    }
    final source = _results ?? visible;
    final filtered = [];
    for (final raw in source) {
      if (raw is! Map) continue;
      final e = _asEventMap(raw);
      if (!allowedIds.contains(e['id'].toString()) || !_matchesDate(e)) {
        continue;
      }
      if (_selectedCategory == 'All Events' ||
          e['category'] == _selectedCategory ||
          (_selectedCategory == 'Workshop' &&
              e['title'].toString().toLowerCase().contains('workshop'))) {
        filtered.add(e);
      }
    }
    return buildHomeEventCards(
      context,
      List.castFrom(filtered),
      (event, colors) async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => EventDetails(event: event, posterColors: colors),
          ),
        );
        if (mounted) setState(() {});
      },
    );
  }
}