import 'package:cloud_firestore/cloud_firestore.dart';

class DatabaseService {
  final String uid;

  DatabaseService({required this.uid, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  // Collection reference
  late final CollectionReference<Map<String, dynamic>> byteChewCollection =
      _firestore.collection('byteChew');

  // Create or update user data
  Future<void> updateUserData(String role, String name) async {
    await byteChewCollection
        .doc(uid)
        .set({
          'role': role,
          'name': name,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true))
        .timeout(const Duration(seconds: 15));
  }

  // Get existing user data
  Future<Map<String, dynamic>?> getUserData() async {
    final document = await byteChewCollection
        .doc(uid)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));

    if (document.exists) {
      return document.data();
    }

    return null;
  }

  // Create user data only if it does not exist
  Future<void> createUserData(String role, String name, String email) async {
    final document = byteChewCollection.doc(uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(document);

      if (!snapshot.exists) {
        transaction.set(document, {
          'role': role,
          'name': name,
          'email': email,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  // Fill in an email or name that an older profile is missing.
  // The role is never touched, so existing roles are preserved.
  Future<void> completeUserData({
    required String email,
    required String name,
    required Map<String, dynamic> existing,
  }) async {
    bool missing(String key) => (existing[key] ?? '').toString().trim().isEmpty;

    final updates = <String, dynamic>{
      if (missing('email') && email.isNotEmpty) 'email': email,
      if (missing('name') && name.isNotEmpty) 'name': name,
    };

    if (updates.isEmpty) return;

    await byteChewCollection
        .doc(uid)
        .set(updates, SetOptions(merge: true))
        .timeout(const Duration(seconds: 15));
  }

  Future<void> deleteUserData() async {
    await byteChewCollection.doc(uid).delete();
  }
}
