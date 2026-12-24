import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:event_tracking_app/services/database.dart';

class AuthService {
  AuthService({
    FirebaseAuth? auth,
    DatabaseService Function(String uid)? databaseFactory,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _databaseFactory =
           databaseFactory ?? ((uid) => DatabaseService(uid: uid));

  final FirebaseAuth _auth;
  final DatabaseService Function(String uid) _databaseFactory;

  // Determine role from university email domain.
  String? _determineUserRole(String? email) {
    if (email == null) return null;

    final normalizedEmail = email.trim().toLowerCase();

    if (normalizedEmail.endsWith('@siswa.unimas.my')) {
      return 'student';
    }

    if (normalizedEmail.endsWith('@unimas.my')) {
      return 'staff';
    }

    return null;
  }

  // Clean up an incomplete authentication session.
  Future<void> _cleanupFailedSession(User? user) async {
    if (user == null || _auth.currentUser?.uid != user.uid) {
      return;
    }

    try {
      await _auth.signOut();
    } catch (e) {
      debugPrint('Authentication cleanup error: $e');
    }
  }

  // Create a profile only if the user does not already have one.
  Future<void> _ensureUserProfile(User user, {String? publicName}) async {
    final email = user.email;

    if (email == null || email.isEmpty) {
      throw StateError('No email was returned by the provider.');
    }

    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('The signed-in account has changed.');
    }

    final role = _determineUserRole(email);

    final isMicrosoft = user.providerData.any(
      (provider) => provider.providerId == 'microsoft.com',
    );

    if (role != null && !isMicrosoft) {
      throw StateError('University accounts must use Microsoft sign-in.');
    }

    if (role == null && isMicrosoft) {
      throw StateError(
        'This Microsoft account is not a recognized UNIMAS account.',
      );
    }

    final db = _databaseFactory(user.uid);
    final existingProfile = await db.getUserData();

    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('The signed-in account has changed.');
    }

    final normalizedEmail = email.trim().toLowerCase();
    final name = (user.displayName ?? publicName ?? '').trim();

    // Preserve existing roles, interests and profile information.
    if (existingProfile != null) {
      // Older public profiles were saved without an email. Complete them,
      // but never fail the sign-in because of this optional repair.
      try {
        await db.completeUserData(
          email: normalizedEmail,
          name: name,
          existing: existingProfile,
        );
      } catch (e) {
        debugPrint('Profile completion skipped: $e');
      }
      return;
    }

    // University and public accounts use the same create-if-missing write,
    // so every profile stores its role, name, email and creation time.
    await db.createUserData(role ?? 'public', name, normalizedEmail);

    if (_auth.currentUser?.uid != user.uid) {
      throw StateError('The signed-in account has changed.');
    }
  }

  // Register with email and password (public users).
  Future<User?> registerWithEmailAndPassword(
    String email,
    String password,
    String inputName,
  ) async {
    User? user;

    try {
      final normalizedEmail = email.trim().toLowerCase();
      final name = inputName.trim();

      if (_determineUserRole(normalizedEmail) != null) {
        throw StateError('Use Microsoft sign-in for your UNIMAS account.');
      }

      final result = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      user = result.user;

      if (user == null) return null;

      await user.updateDisplayName(name);

      await _ensureUserProfile(user, publicName: name);

      return user;
    } on FirebaseAuthException catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Registration error: ${e.code}');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    } catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Registration error: $e');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    }
  }

  // Sign in with email and password (public users).
  Future<User?> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    User? user;

    try {
      final normalizedEmail = email.trim().toLowerCase();

      if (_determineUserRole(normalizedEmail) != null) {
        return null;
      }

      final result = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      user = result.user;

      if (user == null) return null;

      // Recover a missing Firestore profile.
      await _ensureUserProfile(user);

      return user;
    } on FirebaseAuthException catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Email login error: ${e.code}');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    } catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Email login error: $e');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    }
  }

  // Sign in with Microsoft (UNIMAS students and staff).
  Future<User?> signInWithMicrosoft() async {
    User? user;

    try {
      final provider = MicrosoftAuthProvider();

      final result = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);

      user = result.user;

      if (user == null) return null;

      if (_determineUserRole(user.email) == null) {
        throw StateError('Please use an authorized UNIMAS account.');
      }

      await _ensureUserProfile(user);

      return user;
    } on FirebaseAuthException catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Microsoft login error: ${e.code}');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    } catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Microsoft login error: $e');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    }
  }

  // Sign in with Google (public users).
  Future<User?> signInWithGoogle() async {
    User? user;

    try {
      UserCredential result;

      if (kIsWeb) {
        result = await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final googleSignIn = GoogleSignIn.instance;

        await googleSignIn.initialize();

        final googleUser = await googleSignIn.authenticate();
        final googleAuth = googleUser.authentication;

        final credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );

        result = await _auth.signInWithCredential(credential);
      }

      user = result.user;

      if (user == null) return null;

      if (_determineUserRole(user.email) != null) {
        throw StateError('University accounts must use Microsoft sign-in.');
      }

      await _ensureUserProfile(user);

      return user;
    } on FirebaseAuthException catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Google authentication error: ${e.code}');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    } on FirebaseException catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Google Firestore error: ${e.code}');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    } catch (e) {
      await _cleanupFailedSession(user);

      debugPrint('Google login error: $e');
      if (ConnectivityService.isNetwork(e)) rethrow;
      return null;
    }
  }

  // Existing account deletion method.
  Future<void> deleteAccount() async {
    try {
      final currentUser = _auth.currentUser;

      if (currentUser == null) {
        throw StateError('No signed-in user to delete.');
      }

      final uid = currentUser.uid;

      await _databaseFactory(uid).deleteUserData();

      await currentUser.delete();
    } on FirebaseAuthException catch (e) {
      debugPrint('Delete account auth error: ${e.code}');
      rethrow;
    } on FirebaseException catch (e) {
      debugPrint('Delete account Firestore error: ${e.code}');
      rethrow;
    } catch (e) {
      debugPrint('Delete account error: $e');
      rethrow;
    }
  }

  // Send password reset.
  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
  }

  // Sign out.
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Authentication state stream.
  Stream<User?> get user => _auth.authStateChanges();
}
