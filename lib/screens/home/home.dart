import 'home_sidebar.dart';
import 'home_event_cards.dart';
import '../event_details/event_details.dart';

import 'package:event_tracking_app/services/auth.dart';

import '../../services/ai_search.dart';
import '../../data/sample_events.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: HomeSidebar(
        userRole: _userRole,
        auth: _auth,
        homeContext: context,
      ),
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
    return buildHomeEventCards(events, (event, colors) async {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => EventDetails(event: event, posterColors: colors),
        ),
      );
      if (mounted) setState(() {});
    });
  }
}
