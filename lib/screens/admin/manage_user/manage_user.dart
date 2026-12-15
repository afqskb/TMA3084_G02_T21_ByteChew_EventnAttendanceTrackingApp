import 'package:event_tracking_app/services/connectivity_service.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/shared/app_themes.dart';
import 'package:event_tracking_app/screens/profile/profile.dart'
    show profileRoleLabel, matricFromEmail;

const _blue = Color(0xff2454ff);
const _pageSize = 20;

/// Tabs shown at the top (Firestore role value -> label).
const _roleTabs = <String, String>{
  'student': 'Students',
  'staff': 'Staff',
  'public': 'Public',
  'organizer': 'Organizers',
  'admin': 'Admins',
};

/// Which roles an admin may switch a user to, based on their CURRENT role.
/// Edit this map to change the policy.
const _allowedRoles = <String, List<String>>{
  'student': ['student', 'organizer', 'admin'],
  'organizer': ['student', 'organizer', 'admin'],
  'staff': ['staff', 'admin'],
  'admin': ['student', 'organizer', 'staff', 'admin'],
  'public': ['public'], // public accounts are locked
};

String _nameOf(Map<String, dynamic> d) {
  final v = d['fullName'] ?? d['username'] ?? d['name'];
  if (v != null && v.toString().trim().isNotEmpty) return v.toString();
  final email = d['email']?.toString();
  return email != null && email.contains('@')
      ? email.split('@').first
      : 'Unnamed user';
}

String _titleCase(String s) => s
    .split(' ')
    .map(
      (w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase(),
    )
    .join(' ');

Widget _avatar(BuildContext context, String? photo, double size) =>
    CircleAvatar(
      radius: size / 2,
      backgroundColor: _blue,
      child: CircleAvatar(
        radius: size / 2 - 2,
        backgroundColor: context.appColors.panelAlt,
        foregroundImage: photo != null && photo.isNotEmpty
            ? NetworkImage(photo)
            : null,
        onForegroundImageError: photo != null && photo.isNotEmpty
            ? (_, _) {}
            : null,
        child: Icon(Icons.person_outline, size: size * .6),
      ),
    );

class UserManagement extends StatefulWidget {
  const UserManagement({super.key});
  @override
  State<UserManagement> createState() => _UserManagementState();
}

class _UserManagementState extends State<UserManagement> {
  final _col = FirebaseFirestore.instance.collection('byteChew');
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _role = 'student';
  String _query = '';
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _users = [];
  QueryDocumentSnapshot<Map<String, dynamic>>? _lastDoc;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;
  int _token = 0; // ignores results from outdated requests

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _load({bool more = false}) async {
    final token = ++_token;
    final role = _role;
    final q = _query;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _users = [];
        _lastDoc = null;
        _hasMore = false;
      }
    });

    try {
      if (q.isEmpty) {
        // Browse mode: one page of the selected role at a time.
        var query = _col.where('role', isEqualTo: role).limit(_pageSize);
        final last = _lastDoc;
        if (more && last != null) query = query.startAfterDocument(last);
        final snap = await query.get();
        if (!mounted || token != _token) return;
        setState(() {
          _users = more ? [..._users, ...snap.docs] : snap.docs;
          if (snap.docs.isNotEmpty) _lastDoc = snap.docs.last;
          _hasMore = snap.docs.length == _pageSize;
          _loading = false;
        });
      } else {
        final docs = await _search(role, q);
        if (!mounted || token != _token) return;
        setState(() {
          _users = docs;
          _hasMore = false;
          _loading = false;
        });
      }
    } on FirebaseException catch (e) {
      debugPrint('User load failed: ${e.code}: ${e.message}');
      if (!mounted || token != _token) return;
      setState(() {
        _loading = false;
        _error = ConnectivityService.isNetwork(e)
            ? ConnectivityService.offline
            : e.code == 'permission-denied'
            ? 'You do not have permission to view users.'
            : 'Could not load users (${e.code}).';
      });
    } catch (e) {
      debugPrint('User load failed: $e');
      if (!mounted || token != _token) return;
      setState(() {
        _loading = false;
        _error = q.isEmpty
            ? 'Could not load users. Please try again.'
            : 'Search failed. If this is the first search, a Firestore '
                  'index may be missing (see the debug console for the link).';
      });
    }
  }

  /// Prefix search inside the selected role, by name and by email
  /// (the matric number is the start of the student email).
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _search(
    String role,
    String q,
  ) async {
    final nameField = role == 'public' ? 'username' : 'fullName';
    final terms = <(String, String)>{
      (nameField, _titleCase(q)),
      (nameField, q.toUpperCase()), // Microsoft names are often ALL CAPS
      ('email', q.toLowerCase()),
    };

    var failed = false;
    final results = await Future.wait(
      terms.map((t) async {
        try {
          final snap = await _col
              .where('role', isEqualTo: role)
              .orderBy(t.$1)
              .startAt([t.$2])
              .endAt(['${t.$2}\uf8ff'])
              .limit(_pageSize)
              .get();
          return snap.docs;
        } catch (e) {
          failed = true;
          debugPrint('Search on ${t.$1} failed: $e');
          return <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        }
      }),
    );

    final byId = {for (final d in results.expand((x) => x)) d.id: d};
    if (byId.isEmpty && failed) throw StateError('search-failed');
    return byId.values.toList()..sort(
      (a, b) =>
          _nameOf(a.data())
              .toLowerCase()
              .compareTo(_nameOf(b.data()).toLowerCase()),
    );
  }

  void _onSearchChanged(String value) {
    setState(() {}); // refresh the clear button
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final q = value.trim();
      if (q == _query) return;
      _query = q;
      _load();
    });
  }

  // ---------------------------------------------------------------------------
  // Role editing
  // ---------------------------------------------------------------------------

  Future<void> _openUser(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data();
    final current = data['role']?.toString() ?? 'public';
    final isSelf = doc.id == FirebaseAuth.instance.currentUser?.uid;

    final newRole = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.appColors.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _UserSheet(data: data, isSelf: isSelf),
    );
    if (newRole == null || newRole == current || !mounted) return;

    final name = _nameOf(data);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Change role?'),
        content: Text(
          '$name will change from ${profileRoleLabel(current)} '
          'to ${profileRoleLabel(newRole)}.'
          '${newRole == 'admin' ? '\n\nAdmins can view all user data and approve or remove events.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ConnectivityService.requireInternet();
      await doc.reference
          .update({
            'role': newRole,
            'roleUpdatedAt': FieldValue.serverTimestamp(),
            'roleUpdatedBy': FirebaseAuth.instance.currentUser?.uid,
          })
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      // The user no longer belongs to this tab.
      setState(() => _users = _users.where((u) => u.id != doc.id).toList());
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('$name is now ${profileRoleLabel(newRole)}.')),
        );
    } on FirebaseException catch (e) {
      debugPrint('Role update failed: ${e.code}: ${e.message}');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'permission-denied'
                ? 'Permission denied. Check the Firestore rules for admin role updates.'
                : 'Could not change role: ${e.code}',
          ),
        ),
      );
    } catch (e) {
      debugPrint('Role update failed: $e');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ConnectivityService.message(
              e,
              'Could not change role. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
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
                    const Text(
                      'Manage Users',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search name, matric number or email',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          ),
                    filled: true,
                    fillColor: colors.panel,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  children: [
                    for (final e in _roleTabs.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            e.value,
                            style: TextStyle(
                              color: _role == e.key ? Colors.white : null,
                            ),
                          ),
                          selected: _role == e.key,
                          selectedColor: _blue,
                          checkmarkColor: Colors.white,
                          shape: const StadiumBorder(),
                          onSelected: (_) {
                            if (_role == e.key) return;
                            setState(() => _role = e.key);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_users.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_users.isEmpty && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_users.isEmpty) {
      return Center(
        child: Text(
          _query.isEmpty
              ? 'No ${_roleTabs[_role]!.toLowerCase()} yet.'
              : 'No ${_roleTabs[_role]!.toLowerCase()} match "$_query".',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      itemCount: _users.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == _users.length) {
          return Center(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  )
                : OutlinedButton(
                    onPressed: () => _load(more: true),
                    child: const Text('Load more'),
                  ),
          );
        }
        return _userTile(_users[i]);
      },
    );
  }

  Widget _userTile(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final colors = context.appColors;
    final data = doc.data();
    final email = data['email']?.toString();
    final matric = data['matricNumber']?.toString() ?? matricFromEmail(email);
    return Material(
      color: colors.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: _avatar(context, data['photoURL']?.toString(), 48),
        title: Text(
          _nameOf(data),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          matric ?? email ?? 'No email on record',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openUser(doc),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Bottom sheet: user details + role picker
// -----------------------------------------------------------------------------

class _UserSheet extends StatefulWidget {
  const _UserSheet({required this.data, required this.isSelf});
  final Map<String, dynamic> data;
  final bool isSelf;
  @override
  State<_UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<_UserSheet> {
  late final String _current = widget.data['role']?.toString() ?? 'public';
  late String _selected = _current;

  List<String> get _options => _allowedRoles[_current] ?? [_current];
  bool get _locked => widget.isSelf || _options.length <= 1;

  Widget _row(String label, String? value) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final email = widget.data['email']?.toString();
    final matric =
        widget.data['matricNumber']?.toString() ?? matricFromEmail(email);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _avatar(context, widget.data['photoURL']?.toString(), 80),
          ),
          const SizedBox(height: 10),
          Text(
            _nameOf(widget.data),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: colors.panelAlt,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _row('Matric number', matric),
                _row('Email', email),
                _row('Faculty', widget.data['faculty']?.toString()),
                _row('Programme', widget.data['programme']?.toString()),
                _row('Phone number', widget.data['phoneNumber']?.toString()),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Role',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final role in _options)
                ChoiceChip(
                  label: Text(
                    profileRoleLabel(role),
                    style: TextStyle(
                      color: _selected == role ? Colors.white : null,
                    ),
                  ),
                  selected: _selected == role,
                  selectedColor: _blue,
                  checkmarkColor: Colors.white,
                  shape: const StadiumBorder(),
                  onSelected: _locked
                      ? null
                      : (_) => setState(() => _selected = role),
                ),
            ],
          ),
          if (_locked) ...[
            const SizedBox(height: 10),
            Text(
              widget.isSelf
                  ? 'You cannot change your own role.'
                  : 'This account type has a fixed role.',
              style: TextStyle(color: colors.border),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _locked || _selected == _current
                ? null
                : () => Navigator.pop(context, _selected),
            style: FilledButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: const Text(
              'Save role',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
