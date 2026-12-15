import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:event_tracking_app/shared/app_themes.dart';
import 'package:event_tracking_app/screens/profile/profile_edit_photo.dart';

import '../admin/admin_dashboard.dart';
import 'unimas_programmes.dart';

const _blue = Color(0xff2454ff);

class Profile extends StatefulWidget {
  const Profile({super.key});
  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  final _user = FirebaseAuth.instance.currentUser;
  late Future<Map<String, dynamic>> _profile = _load();

  Future<Map<String, dynamic>> _load() async {
    final user = _user;
    if (user == null) return {};
    final doc = await FirebaseFirestore.instance
        .collection('byteChew')
        .doc(user.uid)
        .get();
    return doc.data() ?? {};
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _profile,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text('Profile')),
          body: Center(
            child: TextButton(
              onPressed: () {
                setState(() {
                  _profile = _load();
                });
              },
              child: const Text('Could not load profile. Retry'),
            ),
          ),
        );
      }
      final data = snapshot.data ?? {};
      final role = data['role']?.toString() ?? 'guest';
      final university = ['student', 'organizer', 'staff'].contains(role);
      final admin = role == 'admin';
      final name =
          (data[university || admin ? 'fullName' : 'username'] ??
                  data['name'] ??
                  _user?.displayName ??
                  _user?.email?.split('@').first ??
                  'Guest')
              .toString();
      final fields = <String, String>{
        if (!admin) (university ? 'Full name' : 'Username'): name,
        if (university) 'Matric number': _value(_matricOf(data, _user)),
        if (university) 'Faculty': _value(data['faculty']),
        if (university) 'Programme': _value(data['programme']),
        if (university) 'Email': _value(_emailOf(data, _user)),
        'Phone number': _value(data['phoneNumber'] ?? _user?.phoneNumber),
        if (admin) 'Email': _value(_emailOf(data, _user)),
        if (admin) 'Address': _value(data['address']),
      };
      final interests = _interests(data);
      final colors = context.appColors;
      return _ProfileFrame(
        title: 'Profile',
        action: TextButton(
          onPressed: _user == null
              ? null
              : () async {
                  await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _EditProfile(
                        data: data,
                        user: _user,
                        university: university,
                        admin: admin,
                        name: name,
                      ),
                    ),
                  );

                  if (mounted) {
                    setState(() {
                      _profile = _load();
                    });
                  }
                },
          child: const Text('Edit'),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: [
            Center(
              child: _avatar(
                context,
                data['photoURL']?.toString() ?? _user?.photoURL,
                112,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.panelAlt,
                  border: Border.all(color: _blue),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(profileRoleLabel(role)),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              decoration: BoxDecoration(
                color: colors.panel,
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  for (final entry in fields.entries) ...[
                    if (entry.key != fields.keys.first)
                      Divider(height: 1, color: colors.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(child: Text(entry.key)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(entry.value, textAlign: TextAlign.end),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (admin) ...[
              const SizedBox(height: 20),
              _primaryButton(
                'Admin Dashboard',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminDashboard()),
                ),
                icon: Icons.dashboard_outlined,
              ),
            ],
            const SizedBox(height: 28),
            const Text(
              'Interests',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (interests.isEmpty) const Text('No saved interests yet.'),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final interest in interests)
                  Chip(
                    label: Text(
                      interest,
                      style: const TextStyle(color: Colors.white),
                    ),
                    backgroundColor: _blue,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () async {
                await FirebaseAuth.instance.signOut();
                if (context.mounted) {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                }
              },
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
            ),
          ],
        ),
      );
    },
  );
}

String profileRoleLabel(String role) => switch (role) {
  'admin' => 'System Admin',
  'organizer' => 'Organiser',
  'student' => 'University Student',
  'staff' => 'Staff',
  'public' => 'Public User',
  _ => 'Guest',
};
String _value(dynamic value) => value == null || value.toString().trim().isEmpty
    ? 'Not set'
    : value.toString();
List<String> _interests(Map<String, dynamic> data) =>
    (data['interests'] is Iterable)
    ? (data['interests'] as Iterable).map((item) => item.toString()).toList()
    : [];

const _studentDomain = '@siswa.unimas.my';

/// "71234@siswa.unimas.my" -> "71234". Returns null for any other domain.
String? matricFromEmail(String? email) {
  final e = email?.trim().toLowerCase();
  if (e == null || !e.endsWith(_studentDomain)) return null;
  final matric = e.substring(0, e.length - _studentDomain.length);
  return matric.isEmpty ? null : matric.toUpperCase();
}

/// Email from Firestore, then Auth, then the Microsoft provider data.
/// (Microsoft sign-in sometimes leaves user.email null.)
String? _emailOf(Map<String, dynamic> data, User? user) =>
    (data['email'] ??
            user?.email ??
            user?.providerData
                .map((p) => p.email)
                .whereType<String>()
                .firstOrNull)
        ?.toString();

/// Derived from the email first; falls back to a stored value.
String? _matricOf(Map<String, dynamic> data, User? user) =>
    matricFromEmail(_emailOf(data, user)) ?? data['matricNumber']?.toString();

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
        child: Icon(Icons.person_outline, size: size * .65),
      ),
    );

Widget _primaryButton(
  String title,
  VoidCallback? onPressed, {
  IconData? icon,
}) => FilledButton(
  onPressed: onPressed,
  style: FilledButton.styleFrom(
    backgroundColor: _blue,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(56),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
  ),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) ...[Icon(icon), const SizedBox(width: 12)],
      Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
      if (icon != null) ...[const Spacer(), const Icon(Icons.chevron_right)],
    ],
  ),
);

class _ProfileFrame extends StatelessWidget {
  const _ProfileFrame({
    required this.title,
    required this.child,
    required this.action,
  });
  final String title;
  final Widget child, action;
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
                    Text(
                      title,
                      style: const TextStyle(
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
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: action,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditProfile extends StatefulWidget {
  const _EditProfile({
    required this.data,
    required this.user,
    required this.university,
    required this.admin,
    required this.name,
  });
  final Map<String, dynamic> data;
  final User user;
  final bool university, admin;
  final String name;
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final Map<String, TextEditingController> _fields = {
    if (!widget.admin)
      (widget.university ? 'fullName' : 'username'): TextEditingController(
        text: widget.name,
      ),
    if (widget.university)
      'faculty': TextEditingController(
        text: widget.data['faculty']?.toString(),
      ),
    if (widget.university)
      'programme': TextEditingController(
        text: widget.data['programme']?.toString(),
      ),
    'phoneNumber': TextEditingController(
      text: (widget.data['phoneNumber'] ?? widget.user.phoneNumber)?.toString(),
    ),
    if (widget.admin)
      'address': TextEditingController(
        text: widget.data['address']?.toString(),
      ),
  };
  late final Set<String> _selected = _interests(widget.data).toSet();
  bool _saving = false;
  late String? _photoUrl =
      widget.data['photoURL']?.toString() ?? widget.user.photoURL;
  static const _labels = {
    'fullName': 'Full name',
    'username': 'Username',
    'faculty': 'Faculty',
    'programme': 'Programme',
    'phoneNumber': 'Phone number',
    'address': 'Address',
  };
  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _fields['fullName'] ?? _fields['username'];
    if (name != null && name.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter your name.')));
      return;
    }
    if (widget.university &&
        _fields['faculty']!.text.trim().isNotEmpty &&
        _fields['programme']!.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your programme.')),
      );
      return;
    }
    setState(() => _saving = true);
    final matric = _matricOf(widget.data, widget.user);
    try {
      await ConnectivityService.requireInternet();
      await FirebaseFirestore.instance
          .collection('byteChew')
          .doc(widget.user.uid)
          .set({
            for (final entry in _fields.entries)
              entry.key: entry.value.text.trim(),
            // if (name != null) 'name': name.text.trim(),
            // if (matric != null) 'matricNumber': matric,
            'name': ?name?.text.trim(),
            'matricNumber': ?matric,
            'interests': _selected.toList(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 15));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile saved successfully.')),
        );
        Navigator.pop(context, true);
      }
    } on FirebaseException catch (error) {
      debugPrint('Profile save failed: ${error.code}: ${error.message}');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ConnectivityService.message(
              error,
              'Could not save profile: ${error.code}',
            ),
          ),
        ),
      );
    } catch (error) {
      debugPrint('Profile save failed: $error');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ConnectivityService.message(
              error,
              'Could not save profile. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  Widget _field(String key) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: _fields[key],
      enabled: !_saving,
      keyboardType: key == 'phoneNumber'
          ? TextInputType.phone
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: _labels[key],
        filled: true,
        fillColor: context.appColors.panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
  List<String> get _faculties => {
    ...unimasProgrammes.keys,
    if (_fields['faculty']!.text.trim().isNotEmpty) _fields['faculty']!.text,
  }.toList();

  List<String> get _programmes => {
    ...?unimasProgrammes[_fields['faculty']!.text],
    if (_fields['programme']!.text.trim().isNotEmpty)
      _fields['programme']!.text,
  }.toList();

  Widget _academicDropdown(String key, List<String> options) {
    final current = _fields[key]!.text;
    final enabled =
        !_saving &&
        (key == 'faculty' || _fields['faculty']!.text.trim().isNotEmpty);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: _labels[key],
          filled: true,
          fillColor: context.appColors.panel,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            dropdownColor: context.appColors.panel,
            value: options.contains(current) ? current : null,
            hint: Text(
              key == 'faculty' ? 'Select faculty' : 'Select programme',
            ),
            items: [
              for (final option in options)
                DropdownMenuItem<String>(
                  value: option,
                  child: Text(
                    option,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: !enabled
                ? null
                : (value) {
                    if (value == null || value == current) return;
                    setState(() {
                      _fields[key]!.text = value;
                      if (key == 'faculty') _fields['programme']!.clear();
                    });
                  },
          ),
        ),
      ),
    );
  }

  Widget _locked(String label, dynamic value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.lock_outline),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text(_value(value)),
    ),
  );
  @override
  Widget build(BuildContext context) => _ProfileFrame(
    title: 'Edit Profile',
    action: const SizedBox.shrink(),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _avatar(context, _photoUrl, 94),
              Positioned(
                right: 0,
                bottom: 0,
                child: ProfilePhotoEditButton(
                  onPhotoUpdated: (url) => setState(() => _photoUrl = url),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (!widget.admin) _field(widget.university ? 'fullName' : 'username'),
        if (widget.university) ...[
          _locked('Matric number', _matricOf(widget.data, widget.user)),
          _academicDropdown('faculty', _faculties),
          _academicDropdown('programme', _programmes),
        ],
        if (widget.university || widget.admin)
          _locked('Email', _emailOf(widget.data, widget.user)),
        _field('phoneNumber'),
        if (widget.admin) _field('address'),
        const SizedBox(height: 12),
        const Text(
          'Interests',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const Text('Choose what you like.'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final interest in {
              'Musical',
              'Book',
              'Sport',
              'Talk',
              'Cultural',
              'Career',
              'Workshop',
              'Volunteer',
              ..._selected,
            })
              FilterChip(
                label: Text(
                  interest,
                  style: TextStyle(
                    color: _selected.contains(interest) ? Colors.white : null,
                  ),
                ),
                selected: _selected.contains(interest),
                selectedColor: _blue,
                checkmarkColor: Colors.white,
                shape: const StadiumBorder(),
                onSelected: _saving
                    ? null
                    : (selected) => setState(() {
                        if (selected) {
                          _selected.add(interest);
                        } else {
                          _selected.remove(interest);
                        }
                      }),
              ),
          ],
        ),
        const SizedBox(height: 32),
        _primaryButton(_saving ? 'Saving...' : 'Save', _saving ? null : _save),
      ],
    ),
  );
}
