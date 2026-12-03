import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
// import 'package:firebase_storage/firebase_storage.dart';
// import 'package:image_picker/image_picker.dart';
import 'package:event_tracking_app/shared/app_themes.dart';
// import 'package:event_tracking_app/services/auth.dart';

class Profile extends StatefulWidget {
  const Profile({super.key});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  final User? _user = FirebaseAuth.instance.currentUser;
  late Future<Map<String, dynamic>> _profile;

// bool _uploadingPhoto = false;

// final ImagePicker _picker = ImagePicker();

@override
void initState() {
  super.initState();
  _profile = _loadProfile();
}

  /// Reads the Firestore profile document. The role is assigned during
  /// registration and is read-only here.
  Future<Map<String, dynamic>> _loadProfile() async {
    final user = _user;
    if (user == null) return {};
    final doc = await FirebaseFirestore.instance
        .collection('byteChew')
        .doc(user.uid)
        .get();
    return doc.data() ?? {};
  }


// Future<void> _changeProfilePhoto() async {
//   final user = FirebaseAuth.instance.currentUser;

//   if (user == null) return;

//   try {
//     // 1. Allow the user to select an image.
//     final XFile? image = await _picker.pickImage(
//       source: ImageSource.gallery,
//       imageQuality: 85,
//       maxWidth: 1024,
//       maxHeight: 1024,
//     );

//     // User cancelled image selection.
//     if (image == null || !mounted) return;

//     setState(() {
//       _uploadingPhoto = true;
//     });

//     // 2. Get the image bytes.
//     final bytes = await image.readAsBytes();

//     // 3. Create a unique Storage location for this user.
//     final fileName =
//         'profile_${DateTime.now().millisecondsSinceEpoch}.jpg';

//     final storageRef = FirebaseStorage.instance
//         .ref()
//         .child('profile_photos')
//         .child(user.uid)
//         .child(fileName);

//     // 4. Upload the image to Firebase Storage.
//     await storageRef.putData(
//       bytes,
//       SettableMetadata(
//         contentType: 'image/jpeg',
//       ),
//     );

//     // 5. Retrieve the download URL.
//     final downloadUrl = await storageRef.getDownloadURL();

//     // 6. Update Firebase Authentication photo URL.
//     await user.updatePhotoURL(downloadUrl);

//     // 7. Update the user's Firestore document.
//     await FirebaseFirestore.instance
//         .collection('byteChew')
//         .doc(user.uid)
//         .set({
//       'photoURL': downloadUrl,
//     }, SetOptions(merge: true));

//     // 8. Refresh the profile.
//     await user.reload();

//     if (!mounted) return;

//     setState(() {
//       _profile = _loadProfile();
//       _uploadingPhoto = false;
//     });

//     ScaffoldMessenger.of(context).showSnackBar(
//       const SnackBar(
//         content: Text('Profile photo updated successfully!'),
//       ),
//     );
//   } catch (e) {
//     if (!mounted) return;

//     setState(() {
//       _uploadingPhoto = false;
//     });

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text('Failed to update profile photo: $e'),
//       ),
//     );
//   }
// }


  String _displayName(Map<String, dynamic> data) {
    final user = _user;
    final fromAuth = user?.displayName?.trim();
    if (fromAuth != null && fromAuth.isNotEmpty) return fromAuth;
    final fromDb = (data['name'] ?? data['fullName'])?.toString().trim();
    if (fromDb != null && fromDb.isNotEmpty) return fromDb;
    return user?.email?.split('@').first ?? 'Guest';
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts.last[0] : '';
    return (first + second).toUpperCase();
  }

  String _roleLabel(String role) => switch (role) {
    'admin' => 'Admin',
    'organizer' => 'Event Organizer',
    'staff' => 'Staff',
    'student' => 'Student',
    _ => 'Guest',
  };

  IconData _roleIcon(String role) => switch (role) {
    'admin' => Icons.admin_panel_settings_outlined,
    'organizer' => Icons.event_note_outlined,
    'staff' => Icons.badge_outlined,
    'student' => Icons.school_outlined,
    _ => Icons.person_outline,
  };

  Widget _avatar(String name, double size, String? photoUrl) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    // final photo = _user?.photoURL;
    final photo = photoUrl;

    final fallback = Container(
      color: colors.panelAlt,
      alignment: Alignment.center,
      child: Text(
        _initials(name),
        style: TextStyle(
          color: scheme.onSurface,
          fontSize: size * .36,
          fontWeight: FontWeight.w500,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [colors.accentStart, colors.accentEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: ClipOval(
        child: (photo == null || photo.isEmpty)
            ? fallback
            : Image.network(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.appColors;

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
                      'Profile',
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back',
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
                child: FutureBuilder<Map<String, dynamic>>(
                  future: _profile,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final data = snapshot.data ?? {};
                    final failed = snapshot.hasError;
                    final role = failed
                        ? 'guest'
                        : (data['role'] as String? ?? 'guest');
                    final name = _displayName(data);

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                      children: [
                        Center(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              _avatar(
                                name,
                                128,
                                data['photoURL']?.toString() ?? _user?.photoURL,
                              ),

                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Material(
                                  color: colors.accentStart,
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    tooltip: 'Edit profile photo',
                                    onPressed: () {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Profile photo editing is not yet implemented '
                                              'due to Firebase Storage billing restrictions.',
                                            ),
                                            duration: Duration(seconds: 3),
                                          ),
                                        );
                                      },
                                    icon: const Icon(
                                      Icons.camera_alt_outlined,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),

                              // if (_uploadingPhoto)
                              //   Positioned.fill(
                              //     child: Container(
                              //       decoration: const BoxDecoration(
                              //         color: Colors.black45,
                              //         shape: BoxShape.circle,
                              //       ),
                              //       child: const Center(
                              //         child: CircularProgressIndicator(
                              //           color: Colors.white,
                              //         ),
                              //       ),
                              //     ),
                              //   ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 24,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 28),

                            // ── Role card ──
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: colors.panel,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: colors.border),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: colors.panelAlt,
                                    ),
                                    child: Icon(
                                      _roleIcon(role),
                                      color: colors.accentText,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Role',
                                          style: TextStyle(
                                            color: scheme.onSurfaceVariant,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _roleLabel(role),
                                          style: TextStyle(
                                            color: scheme.onSurface,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            // ── Log out ──
                            Material(
                              color: colors.panel,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: BorderSide(color: colors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () async {
                                  await FirebaseAuth.instance.signOut();
                                  if (!context.mounted) return;
                                  Navigator.of(context).popUntil((route) => route.isFirst);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: colors.panelAlt,
                                        ),
                                        child: Icon(Icons.logout, color: scheme.error),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          'Log out',
                                          style: TextStyle(
                                            color: scheme.error,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            if (failed) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Could not load your role. Please try again later.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: scheme.error),
                              ),
                            ],
                                                    
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}