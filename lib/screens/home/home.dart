import '../campus_map/campus_map.dart';
import '../event_details/event_details.dart';

import 'package:event_tracking_app/services/auth.dart';

import '../../services/ai_search.dart';
import '../../data/sample_events.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:event_tracking_app/screens/settings/settings.dart';
import 'package:event_tracking_app/screens/profile/profile.dart';
import 'package:event_tracking_app/screens/event_booked/event_booked.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final AuthService _auth = AuthService();
  final TextEditingController _searchController = TextEditingController();

  final AISearchService _ai = AISearchService();
  bool _isSearching = false;
  List<Map<String, dynamic>>? _results;
  String? _searchError;
  String _userRole = 'guest';

  List<Map<String, dynamic>> get _visibleEvents => sampleEvents
      .where(
        (e) =>
            e['status'] == 'published' &&
            (_universityAccess || e['visibility'] == 'public'),
      )
      .toList();

  Future<void> _performAISearch() async {
    if (_isSearching || _roleLoading) return;
    FocusScope.of(context).unfocus();
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _results = null;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _isSearching = true;
      _searchError = null;
    });
    try {
      final result = await _ai.searchEvents(
        query: query,
        events: _visibleEvents,
        userRole: _userRole,
      );
      if (!mounted) return;
      setState(() => _results = result);
    } catch (e) {
      debugPrint('AI search: $e');
      if (!mounted) return;
      setState(() {
        _results = null;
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
    });
  }

  bool _roleLoading = true;
  bool get _universityAccess =>
      ['student', 'staff', 'organizer', 'admin'].contains(_userRole);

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
    return data?['role'] as String? ?? 'guest';
  }

  @override
  void initState() {
    super.initState();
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

  final List<String> _categories = [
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

  bool _matchesDate(Map<String, dynamic> event) {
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
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Color(0xff6a8dff),
            surface: Color(0xff101b49),
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (mounted && range != null) setState(() => _dateRange = range);
  }

  String _filterDateLabel(DateTime date) =>
      '${date.day}/${date.month}/${date.year}';

  Widget _buildDateFilter() {
    final range = _dateRange;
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
              foregroundColor: const Color(0xffb8caff),
              backgroundColor: const Color(0xff090d18),
              side: const BorderSide(color: Color(0xff304d9e)),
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
            icon: const Icon(Icons.filter_alt_off, color: Color(0xffb8caff)),
          ),
      ],
    );
  }

  bool get _canManageEvents => _userRole == 'organizer' || _userRole == 'admin';

  bool get _isAdmin => _userRole == 'admin';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showPlaceholder(String feature) {
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature will be implemented later.')),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool active = false,
    bool outlined = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: active
                ? const LinearGradient(
                    colors: [Color(0xff6a8dff), Color(0xff2a55e8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            border: outlined
                ? Border.all(color: const Color(0xff3b63f0))
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 24,
                    color: active ? Colors.white : const Color(0xffbcd0ff),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: active ? Colors.white : const Color(0xffd5dbf0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openDrawerPage(Widget page) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _buildSidebar() {
    final user = FirebaseAuth.instance.currentUser;
    return Drawer(
      width: 320,
      backgroundColor: const Color(0xff04060f),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
        side: BorderSide(color: Color(0xff304d9e)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff0a1026), Color(0xff04060f), Color(0xff02030a)],
            stops: [0, .45, 1],
          ),
        ),
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.bottomLeft,
              radius: 1.15,
              colors: [Color(0x592a55e8), Color(0x002a55e8)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(28, 48, 18, 24),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x731b3fbf), Color(0x001b3fbf)],
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ByteChew',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Campus events, found for you',
                              style: TextStyle(
                                color: Color(0xff9fb2ea),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xff0b1a40),
                          border: Border.all(color: const Color(0xff2a55e8)),
                        ),
                        child: IconButton(
                          tooltip: 'Close menu',
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 28),
                  child: Divider(height: 1, color: Color(0xff2a3f8f)),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 25, 24, 8),
                    children: [
                      _buildDrawerItem(
                        icon: Icons.home_outlined,
                        title: 'Home',
                        active: true,
                        onTap: () => Navigator.pop(context),
                      ),
                      _buildDrawerItem(
                        icon: Icons.event_available_outlined,
                        title: 'Booked Events',
                        onTap: () => _openDrawerPage(const EventJoined()),
                      ),
                      _buildDrawerItem(
                        icon: Icons.location_on_outlined,
                        title: 'Campus Map',
                        onTap: () =>
                            _openDrawerPage(CampusMap(userRole: _userRole)),
                      ),
                      _buildDrawerItem(
                        icon: Icons.settings_outlined,
                        title: 'Settings',
                        onTap: () => _openDrawerPage(const UserSettings()),
                      ),
                      if (_canManageEvents) ...[
                        const Divider(color: Color(0xff2a3f8f)),
                        const Text(
                          'EVENT MANAGEMENT',
                          style: TextStyle(
                            color: Color(0xff9fb2ea),
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          icon: Icons.add_circle_outline,
                          title: 'Create Event',
                          onTap: () => _showPlaceholder('Create Event'),
                        ),
                        _buildDrawerItem(
                          icon: Icons.event_note_outlined,
                          title: 'Manage My Events',
                          onTap: () => _showPlaceholder('Manage My Events'),
                        ),
                      ],
                      if (_isAdmin) ...[
                        const Divider(color: Color(0xff2a3f8f)),
                        const Text(
                          'ADMINISTRATION',
                          style: TextStyle(
                            color: Color(0xff9fb2ea),
                            fontSize: 12,
                          ),
                        ),
                        _buildDrawerItem(
                          icon: Icons.fact_check_outlined,
                          title: 'Review Event Submissions',
                          onTap: () =>
                              _showPlaceholder('Review Event Submissions'),
                        ),
                        _buildDrawerItem(
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'User Management',
                          onTap: () => _showPlaceholder('User Management'),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 38),
                  child: Column(
                    children: [
                      const Divider(color: Color(0xff2a3f8f), height: 1),
                      const SizedBox(height: 16),
                      Material(
                        color: Colors.transparent,
                        child: Ink(
                          height: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(36),
                            border: Border.all(color: const Color(0xff2a3f8f)),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xff07102a), Color(0xff0f1f55)],
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(36),
                            onTap: () => _openDrawerPage(const Profile()),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xff0b1a40),
                                      border: Border.all(
                                        color: const Color(0xff5b8cff),
                                        width: 2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.person_outline,
                                      color: Colors.white,
                                      size: 34,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user?.displayName ??
                                              user?.email?.split('@').first ??
                                              'Name',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const Text(
                                          'View profile',
                                          style: TextStyle(
                                            color: Color(0xff8fa6e8),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Color(0xff8fa6e8),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildDrawerItem(
                        icon: Icons.logout,
                        title: 'Log out',
                        outlined: true,
                        onTap: () async {
                          Navigator.pop(context);
                          await _auth.signOut();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _buildSidebar(),
      drawerScrimColor: const Color(0x99000000),
      extendBodyBehindAppBar: true,
      backgroundColor: const Color(0xff05060a),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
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
                color: const Color(0xff0b1a40),
                border: Border.all(color: const Color(0xff2a55e8)),
              ),
              child: const Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(Icons.notifications_outlined, size: 26),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: CircleAvatar(
                      radius: 4,
                      backgroundColor: Color(0xff4a8bff),
                    ),
                  ),
                ],
              ),
            ),
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (context) {
                  return SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.notifications_none_rounded,
                            size: 44,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Notifications',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'You will see event reminders, updates, '
                            'and other notifications here.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),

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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 76, 24, 50),
            children: [
              Container(
                height: 84,
                padding: const EdgeInsets.fromLTRB(19, 8, 14, 8),
                decoration: BoxDecoration(
                  color: const Color(0xff090d18),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xff3b63f0)),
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
                        }),
                        onSubmitted: (_) => _performAISearch(),
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'What events are you looking for?',
                          hintStyle: TextStyle(
                            color: Color(0xffa6b9ef),
                            fontSize: 16,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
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
                          color: const Color(0xff15265b),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 14,
                              color: Color(0xffb8caff),
                            ),
                            SizedBox(width: 5),
                            Text(
                              'AI',
                              style: TextStyle(
                                color: Color(0xffb8caff),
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
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Colors.white70,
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
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [Color(0xff6a8dff), Color(0xff2a55e8)],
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
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.arrow_upward,
                                    size: 28,
                                    color: Colors.white,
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
                            color: const Color(0xff090d18),
                            gradient: selected
                                ? const LinearGradient(
                                    colors: [
                                      Color(0xff6a8dff),
                                      Color(0xff2a55e8),
                                    ],
                                  )
                                : null,
                            border: Border.all(color: const Color(0xff304d9e)),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(
                              fontSize: 14,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xffb8caff),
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
                  const Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: Color(0xff6a8dff),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isSearching
                        ? 'AI is sorting events...'
                        : _results != null
                        ? 'Sorted by: AI search'
                        : 'Sorted by: your interests',
                    style: const TextStyle(
                      color: Color(0xffa6b9ef),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_searchError != null)
                Text(
                  _searchError!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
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

  String _eventDate(dynamic value) {
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return 'Date to be announced';
    final d = parsed.toUtc().add(const Duration(hours: 8));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} | ${d.hour % 12 == 0 ? 12 : d.hour % 12}.${two(d.minute)}${d.hour < 12 ? 'AM' : 'PM'}';
  }

  List<Widget> _buildEvents() {
    final visible = _visibleEvents;
    final allowedIds = visible.map((e) => e['id']).toSet();
    final events = (_results ?? visible)
        .where((e) => allowedIds.contains(e['id']) && _matchesDate(e))
        .where(
          (e) =>
              _selectedCategory == 'All Events' ||
              e['category'] == _selectedCategory ||
              (_selectedCategory == 'Workshop' &&
                  e['title'].toString().toLowerCase().contains('workshop')),
        )
        .toList();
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
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  EventDetails(event: e, posterColors: palettes[i % 3]),
            ),
          );
          if (mounted) setState(() {});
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
}
