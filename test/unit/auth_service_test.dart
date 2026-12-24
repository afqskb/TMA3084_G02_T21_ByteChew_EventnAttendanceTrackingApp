import 'package:event_tracking_app/services/auth.dart';
import 'package:event_tracking_app/services/database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _Provider extends Fake implements UserInfo {
  _Provider(this.providerId);
  @override
  final String providerId;
}

class _User extends Fake implements User {
  _User(this.email, {String provider = 'password', String? name})
    : displayName = name,
      providerData = [_Provider(provider)];

  @override
  final String uid = 'test-user';
  @override
  final String? email;
  @override
  String? displayName;
  @override
  final List<UserInfo> providerData;

  bool deleted = false;

  @override
  Future<void> updateDisplayName(String? displayName) async {
    this.displayName = displayName;
  }

  @override
  Future<void> delete() async {
    deleted = true;
  }
}

class _Credential extends Fake implements UserCredential {
  _Credential(this.user);

  @override
  final User? user;
}

class _Auth extends Fake implements FirebaseAuth {
  _User? nextUser;
  Object? error;
  int calls = 0;
  int signOuts = 0;
  String? receivedEmail;
  String? receivedPassword;
  String? resetEmail;

  @override
  User? currentUser;

  Future<UserCredential> _authenticate() async {
    calls++;
    if (error != null) throw error!;
    currentUser = nextUser;
    return _Credential(nextUser);
  }

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    receivedEmail = email;
    receivedPassword = password;
    return _authenticate();
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    receivedEmail = email;
    receivedPassword = password;
    return _authenticate();
  }

  @override
  Future<UserCredential> signInWithProvider(AuthProvider provider) {
    return _authenticate();
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    resetEmail = email;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    currentUser = null;
  }

  @override
  Stream<User?> authStateChanges() => Stream.value(currentUser);
}

class _Database extends Fake implements DatabaseService {
  @override
  final String uid = 'test-user';

  Map<String, dynamic>? profile;
  Object? readError;
  Object? completeError;
  int writes = 0;
  bool deleted = false;

  @override
  Future<Map<String, dynamic>?> getUserData() async {
    if (readError != null) throw readError!;
    return profile;
  }

  @override
  Future<void> updateUserData(String role, String name) async {
    writes++;
    profile = {'role': role, 'name': name};
  }

  @override
  Future<void> createUserData(String role, String name, String email) async {
    writes++;
    profile = {'role': role, 'name': name, 'email': email};
  }

  @override
  Future<void> completeUserData({
    required String email,
    required String name,
    required Map<String, dynamic> existing,
  }) async {
    if (completeError != null) throw completeError!;
    final updates = <String, dynamic>{
      if ((existing['email'] ?? '').toString().isEmpty) 'email': email,
      if ((existing['name'] ?? '').toString().isEmpty && name.isNotEmpty)
        'name': name,
    };
    if (updates.isEmpty) return;
    writes++;
    profile = {...existing, ...updates};
  }

  @override
  Future<void> deleteUserData() async {
    deleted = true;
  }
}

void main() {
  late _Auth auth;
  late _Database db;
  late AuthService service;

  setUp(() {
    auth = _Auth();
    db = _Database();
    service = AuthService(
      auth: auth,
      databaseFactory: (uid) {
        expect(uid, db.uid);
        return db;
      },
    );
  });

  group('AuthService', () {
    test(
      'Registration normalizes email and name and creates public profile',
      () async {
        auth.nextUser = _User('visitor@example.com');
        final user = await service.registerWithEmailAndPassword(
          ' VISITOR@EXAMPLE.COM ',
          'Password123!',
          ' Test Visitor ',
        );

        expect(user, same(auth.nextUser));
        expect(auth.receivedEmail, 'visitor@example.com');
        expect(auth.receivedPassword, 'Password123!');
        expect(user?.displayName, 'Test Visitor');
        expect(db.profile, {
          'role': 'public',
          'name': 'Test Visitor',
          'email': 'visitor@example.com',
        });
        expect(db.writes, 1);
      },
    );

    test(
      'University email registration is rejected before Firebase call',
      () async {
        for (final email in [' student@SISWA.UNIMAS.MY ', 'staff@unimas.my']) {
          expect(
            await service.registerWithEmailAndPassword(
              email,
              'Password123!',
              'Test',
            ),
            isNull,
          );
        }
        expect(auth.calls, 0);
        expect(db.writes, 0);
      },
    );

    test('University email password login is rejected', () async {
      for (final email in [' STUDENT@SISWA.UNIMAS.MY ', 'staff@unimas.my']) {
        expect(
          await service.signInWithEmailAndPassword(email, 'Password123!'),
          isNull,
        );
      }
      expect(auth.calls, 0);
    });

    test('Public login recovers a missing Firestore profile', () async {
      auth.nextUser = _User('visitor@example.com', name: 'Visitor');

      final result = await service.signInWithEmailAndPassword(
        ' VISITOR@EXAMPLE.COM ',
        'Password123!',
      );

      expect(result, same(auth.nextUser));
      expect(auth.receivedEmail, 'visitor@example.com');
      expect(db.profile, {
        'role': 'public',
        'name': 'Visitor',
        'email': 'visitor@example.com',
      });
      expect(db.writes, 1);
    });

    test('Existing profile and role are preserved at login', () async {
      auth.nextUser = _User('visitor@example.com');
      db.profile = {
        'role': 'admin',
        'name': 'Existing Name',
        'email': 'visitor@example.com',
      };

      expect(
        await service.signInWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
        ),
        same(auth.nextUser),
      );

      expect(db.profile?['role'], 'admin');
      expect(db.profile?['name'], 'Existing Name');
      expect(db.writes, 0);
    });

    test('Login adds the missing email to an older public profile', () async {
      auth.nextUser = _User('visitor@example.com');
      db.profile = {'role': 'public', 'name': 'Visitor'};

      expect(
        await service.signInWithEmailAndPassword(
          ' VISITOR@EXAMPLE.COM ',
          'Password123!',
        ),
        same(auth.nextUser),
      );

      expect(db.profile, {
        'role': 'public',
        'name': 'Visitor',
        'email': 'visitor@example.com',
      });
      expect(db.writes, 1);
    });

    test('Profile completion failure does not sign the user out', () async {
      auth.nextUser = _User('visitor@example.com');
      db.profile = {'role': 'public', 'name': 'Visitor'};
      db.completeError = StateError('Simulated write failure');

      expect(
        await service.signInWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
        ),
        same(auth.nextUser),
      );
      expect(auth.signOuts, 0);
    });

    test('Registration returns null when credential has no user', () async {
      expect(
        await service.registerWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
          'Visitor',
        ),
        isNull,
      );
      expect(db.writes, 0);
    });

    test('Login returns null when credential has no user', () async {
      expect(
        await service.signInWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
        ),
        isNull,
      );
      expect(db.writes, 0);
    });

    test('Invalid email login returns null', () async {
      auth.error = FirebaseAuthException(code: 'invalid-credential');

      expect(
        await service.signInWithEmailAndPassword(
          'visitor@example.com',
          'WrongPassword',
        ),
        isNull,
      );
    });

    test('Duplicate registration returns null', () async {
      auth.error = FirebaseAuthException(code: 'email-already-in-use');

      expect(
        await service.registerWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
          'Visitor',
        ),
        isNull,
      );
    });

    test('Network login error is propagated', () async {
      final error = FirebaseAuthException(code: 'network-request-failed');
      auth.error = error;

      await expectLater(
        service.signInWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
        ),
        throwsA(same(error)),
      );
    });

    test('Network registration error is propagated', () async {
      final error = FirebaseAuthException(code: 'network-request-failed');
      auth.error = error;

      await expectLater(
        service.registerWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
          'Visitor',
        ),
        throwsA(same(error)),
      );
    });

    test('Profile read failure signs out incomplete session', () async {
      auth.nextUser = _User('visitor@example.com');
      db.readError = StateError('Simulated profile failure');

      expect(
        await service.signInWithEmailAndPassword(
          'visitor@example.com',
          'Password123!',
        ),
        isNull,
      );
      expect(auth.signOuts, 1);
      expect(auth.currentUser, isNull);
    });

    test('Microsoft student account creates student profile', () async {
      auth.nextUser = _User(
        'student@siswa.unimas.my',
        provider: 'microsoft.com',
        name: 'Student',
      );

      expect(await service.signInWithMicrosoft(), same(auth.nextUser));
      expect(db.profile?['role'], 'student');
      expect(db.profile?['email'], 'student@siswa.unimas.my');
    });

    test('Microsoft staff account creates staff profile', () async {
      auth.nextUser = _User(
        'staff@unimas.my',
        provider: 'microsoft.com',
        name: 'Staff',
      );

      expect(await service.signInWithMicrosoft(), same(auth.nextUser));
      expect(db.profile?['role'], 'staff');
    });

    test(
      'Microsoft account outside UNIMAS is rejected and signed out',
      () async {
        auth.nextUser = _User('visitor@example.com', provider: 'microsoft.com');

        expect(await service.signInWithMicrosoft(), isNull);
        expect(auth.signOuts, 1);
        expect(db.writes, 0);
      },
    );

    test(
      'University account using password provider cannot create profile',
      () async {
        auth.nextUser = _User('student@siswa.unimas.my');

        expect(await service.signInWithMicrosoft(), isNull);
        expect(auth.signOuts, 1);
        expect(db.writes, 0);
      },
    );

    test('Account deletion removes profile then user', () async {
      final user = _User('visitor@example.com');
      auth.currentUser = user;

      await service.deleteAccount();
      expect(db.deleted, isTrue);
      expect(user.deleted, isTrue);
    });

    test('Account deletion without authentication fails', () async {
      await expectLater(service.deleteAccount(), throwsStateError);
      expect(db.deleted, isFalse);
    });

    test('Password reset normalizes email', () async {
      await service.sendPasswordReset(' VISITOR@EXAMPLE.COM ');
      expect(auth.resetEmail, 'visitor@example.com');
    });

    test('Sign out clears current user', () async {
      auth.currentUser = _User('visitor@example.com');
      await service.signOut();

      expect(auth.signOuts, 1);
      expect(auth.currentUser, isNull);
    });

    test('User stream exposes current authentication state', () async {
      auth.currentUser = _User('visitor@example.com');
      expect(await service.user.first, same(auth.currentUser));
    });
  });
}
