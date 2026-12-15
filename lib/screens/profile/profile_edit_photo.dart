import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:event_tracking_app/shared/app_themes.dart';

/// Camera button for the profile avatar. Picks an image, uploads it to
/// Firebase Storage, then saves the download URL to Firebase Auth and
/// Firestore.
///
/// REQUIRES: Firebase Storage enabled (Blaze plan), plus the
/// `firebase_storage` and `image_picker` packages in pubspec.yaml.
///
/// Usage in profile.dart:
/// ```dart
/// ProfilePhotoEditButton(
///   onPhotoUpdated: (_) => setState(() => _profile = _loadProfile()),
/// )
/// ```
class ProfilePhotoEditButton extends StatefulWidget {
  const ProfilePhotoEditButton({super.key, this.onPhotoUpdated});

  /// Called with the new download URL after a successful upload.
  final ValueChanged<String>? onPhotoUpdated;

  @override
  State<ProfilePhotoEditButton> createState() => _ProfilePhotoEditButtonState();
}

class _ProfilePhotoEditButtonState extends State<ProfilePhotoEditButton> {
  final ImagePicker _picker = ImagePicker();
  bool _uploading = false;

  Future<void> _changeProfilePhoto() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // 1. Let the user select an image.
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 512,
        maxHeight: 512,
      );

      // User cancelled.
      if (image == null || !mounted) return;

      setState(() => _uploading = true);
      await ConnectivityService.requireInternet();

      // 2. Read the image bytes.
      final bytes = await image.readAsBytes();

      // 3. Unique Storage path for this user.
      final fileName = 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('profile_photos')
          .child(user.uid)
          .child(fileName);

      // 4. Upload.
      await storageRef.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );

      // 5. Get the download URL.
      final downloadUrl = await storageRef.getDownloadURL();

      // 6. Update Firebase Auth photo URL.
      await user.updatePhotoURL(downloadUrl);

      // 7. Update the Firestore user document.
      await FirebaseFirestore.instance
          .collection('byteChew')
          .doc(user.uid)
          .set({'photoURL': downloadUrl}, SetOptions(merge: true))
          .timeout(const Duration(seconds: 15));

      // 8. Refresh the cached user.
      await user.reload();

      if (!mounted) return;
      setState(() => _uploading = false);

      widget.onPhotoUpdated?.call(downloadUrl);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated successfully!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ConnectivityService.message(
              e,
              'Failed to update profile photo: $e',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Material(
      color: colors.accentStart,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: 'Edit profile photo',
        onPressed: _uploading ? null : _changeProfilePhoto,
        icon: _uploading
            ? const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(
                Icons.camera_alt_outlined,
                color: Colors.white,
                size: 16,
              ),
      ),
    );
  }
}
