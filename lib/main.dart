import 'package:event_tracking_app/screens/event_details/event_details.dart';
import 'package:event_tracking_app/screens/notifications/notifications.dart';
import 'package:event_tracking_app/services/local_notification_service.dart';
import 'package:event_tracking_app/screens/wrapper.dart';
import 'package:event_tracking_app/services/auth.dart';
import 'package:event_tracking_app/services/theme_service.dart';
import 'package:event_tracking_app/shared/app_themes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:event_tracking_app/models/app_user.dart';
import 'package:logger/logger.dart';
import 'package:event_tracking_app/services/attendance.dart';

import 'firebase_options.dart';

final _navigatorKey = GlobalKey<NavigatorState>();
Future<void> _markOpenedNotificationRead(
  String uid,
  String notificationId,
) async {
  if (FirebaseAuth.instance.currentUser?.uid != uid) return;

  try {
    final ref = FirebaseFirestore.instance
        .collection('byteChew')
        .doc(uid)
        .collection('notifications')
        .doc(notificationId);

    final doc = await ref.get(const GetOptions(source: Source.server));

    if (FirebaseAuth.instance.currentUser?.uid != uid) return;

    if (doc.exists && doc.data()?['isRead'] != true) {
      await ref.update({'isRead': true});
    }
  } catch (e) {
    debugPrint('Unable to mark opened notification as read: $e');
  }
}

Future<void> _openLocalNotification(String payload) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;

  if (uid == null) return;

  // FR-17: Scheduled event reminder.
  if (payload.startsWith('${uid}_')) {
    final eventId = payload.substring(uid.length + 1);

    if (eventId.isEmpty) return;

    _markOpenedNotificationRead(uid, 'fr17_reminder_$eventId');

    await _openReminder(payload);
    return;
  }

  // FR-18: Event update or cancellation.
  final parts = payload.split(':');

  if ((parts.length != 3 && parts.length != 4) ||
      parts[1] != uid ||
      parts[2].isEmpty) {
    return;
  }

  final type = parts[0];
  final eventId = parts[2];

  if (type == 'fr18_update') {
    if (parts.length == 4 && parts[3].isNotEmpty) {
      _markOpenedNotificationRead(uid, parts[3]);
    }

    await _openReminder('${uid}_$eventId');
    return;
  }

  if (parts.length != 3) return;

  if (type != 'fr18_cancel') return;

  _markOpenedNotificationRead(uid, 'cancel_$eventId');

  final nav = _navigatorKey.currentState;

  if (nav == null ||
      !nav.mounted ||
      FirebaseAuth.instance.currentUser?.uid != uid) {
    return;
  }

  await nav.push(
    MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
  );
}

Future<void> _openReminder(String payload) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;

  if (uid == null || !payload.startsWith('${uid}_')) return;

  final id = payload.substring(uid.length + 1);
  if (id.isEmpty) return;

  try {
    final db = FirebaseFirestore.instance;

    // FR-17: Verify that the user still has a confirmed booking.
    final booking = await db
        .collection('byteChew')
        .doc(uid)
        .collection('eventBookings')
        .doc(id)
        .get(const GetOptions(source: Source.server));

    if (!booking.exists || FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }

    final doc = await db
        .collection('events')
        .doc(id)
        .get(const GetOptions(source: Source.server));

    final event = doc.data();

    if (event == null || FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }

    // Do not open cancelled or unpublished events.
    final status = (event['status'] ?? '').toString().trim().toLowerCase();

    if (status != 'published' ||
        event['cancelled'] == true ||
        event['isCancelled'] == true) {
      return;
    }

    final nav = _navigatorKey.currentState;

    if (nav == null || !nav.mounted) return;

    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EventDetails(event: {...event, 'id': id, 'remote': true}),
      ),
    );
  } catch (e) {
    debugPrint('Unable to open reminder: $e');
  }
}

const String webVapidKey =
    'BOnmSlF13v1ntt9-HWwTVCKWvHnH_MaqtA0YPEfZDy14Q82eGpX5zR3aL1lQjKFNyj6f4MD1ChVobe01V5Lj9bc';

// Keep track of the latest Firebase Installation ID.
String? _latestFid;
String? _fidUserId;

// Save the Firebase Installation ID to the signed-in user's Firestore profile.
Future<void> _saveFid(String uid, String fid) async {
  try {
    await FirebaseFirestore.instance
        .collection('byteChew')
        .doc(uid)
        .collection('fcmInstallations')
        .doc(fid)
        .set({
          'fid': fid,
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
          'updatedAt': FieldValue.serverTimestamp(),
        });

    debugPrint('FCM Installation ID saved successfully.');
  } catch (e) {
    debugPrint('Unable to save FCM Installation ID: $e');
  }
}

// Remove an old device registration.
Future<void> _removeFid(String uid, String fid) async {
  try {
    await FirebaseFirestore.instance
        .collection('byteChew')
        .doc(uid)
        .collection('fcmInstallations')
        .doc(fid)
        .delete();

    debugPrint('Old FCM Installation ID removed.');
  } catch (e) {
    debugPrint('Unable to remove old FCM Installation ID: $e');
  }
}

// Keep the device registration linked to the currently signed-in user.
Future<void> _syncFidWithUser(User? user) async {
  final newUid = user?.uid;
  final previousUid = _fidUserId;
  final fid = _latestFid;

  // Remove this device from the previous user's account.
  if (previousUid != null && previousUid != newUid && fid != null) {
    await _removeFid(previousUid, fid);
  }

  _fidUserId = newUid;

  // Save this device under the new user's account.
  if (newUid != null && fid != null) {
    await _saveFid(newUid, fid);
  }
}

// Android background message handler.
// This must remain a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  Logger().d('Background notification received: ${message.messageId}');
}

Future<void> initializeFirebaseMessaging() async {
  final logger = Logger();

  try {
    final messaging = FirebaseMessaging.instance;

    // Register the background handler on Android.
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }

    // Listen for Firebase Installation ID registration.
    // This must be set up before calling register().
    messaging.onRegistered.listen(
      (String installationId) async {
        logger.d('FCM Installation ID received.');

        final previousFid = _latestFid;
        final currentUser = FirebaseAuth.instance.currentUser;
        final ownerUid = _fidUserId ?? currentUser?.uid;

        // Remove an outdated device registration if the FID changes.
        if (previousFid != null &&
            previousFid != installationId &&
            ownerUid != null) {
          await _removeFid(ownerUid, previousFid);
        }

        _latestFid = installationId;

        // Save the FID if someone is currently signed in.
        if (currentUser != null) {
          _fidUserId = currentUser.uid;
          await _saveFid(currentUser.uid, installationId);
        }
      },
      onError: (Object e) {
        logger.d('FCM Installation ID error: $e');
      },
    );

    // Listen for user sign-in and sign-out changes.
    FirebaseAuth.instance.authStateChanges().listen(
      (user) async {
        await _syncFidWithUser(user);
      },
      onError: (Object e) {
        logger.d('Authentication state error: $e');
      },
    );

    // Listen for messages while the app is open.
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      logger.d('Foreground notification received.');

      logger.d('Notification title: ${message.notification?.title}');
      logger.d('Notification body: ${message.notification?.body}');
      logger.d('Notification data: ${message.data}');
    });

    // Listen when a user taps a notification while the app is in background.
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      logger.d('User opened the app from a notification.');
      logger.d('Notification data: ${message.data}');
    });

    // Check whether a notification opened the terminated app.
    final initialMessage = await messaging.getInitialMessage();

    if (initialMessage != null) {
      logger.d('App opened from a terminated notification.');
      logger.d('Notification data: ${initialMessage.data}');
    }

    // Ask the user for notification permission.
    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    logger.d('Notification permission: ${settings.authorizationStatus}');

    // Register the app with FCM using its Firebase Installation ID.
    // Web requires the public VAPID key.
    try {
      await messaging.register(vapidKey: kIsWeb ? webVapidKey : null);

      logger.d('FCM registration requested successfully.');
    } catch (e) {
      logger.d('FCM registration error: $e');
    }
  } catch (e) {
    logger.d('Firebase Messaging initialization error: $e');
  }
}

void main() async {
  final logger = Logger();

  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseInitialized = false;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    firebaseInitialized = true;
    logger.d('Firebase initialized successfully!');
  } catch (e) {
    logger.d('Firebase initialization error: $e');
  }

  if (firebaseInitialized) {
    try {
      const webDebugToken = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');

      await FirebaseAppCheck.instance.activate(
        providerWeb: WebDebugProvider(
          debugToken: webDebugToken.isNotEmpty ? webDebugToken : null,
        ),
        providerAndroid: const AndroidPlayIntegrityProvider(),
      );

      logger.d('Firebase App Check initialized successfully!');
    } catch (e) {
      logger.d('Firebase App Check initialization error: $e');
    }

    await initializeFirebaseMessaging();

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await LocalNotificationService.instance.initialize();

        LocalNotificationService.instance.onTap = _openLocalNotification;
        Attendance.instance;

        logger.d('Local notifications initialized successfully.');
      } catch (e) {
        logger.d('Local notification initialization error: $e');
      }
    }
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeService()..loadTheme(),
      child: const MyApp(),
    ),
  );
  if (firebaseInitialized &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    final service = LocalNotificationService.instance;
    final payload = service.launchPayload;
    service.launchPayload = null;
    if (payload != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Allow Firebase Auth to restore the signed-in account.
        try {
          await FirebaseAuth.instance.authStateChanges().first.timeout(
            const Duration(seconds: 5),
          );
        } catch (e) {
          debugPrint('Unable to restore notification account: $e');
          return;
        }

        if (FirebaseAuth.instance.currentUser == null) return;

        await _openLocalNotification(payload);
      });
    }
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamProvider<AppUser?>.value(
      value: AuthService().user.map(
        (firebaseUser) =>
            firebaseUser == null ? null : AppUser(uid: firebaseUser.uid),
      ),
      initialData: null,
      child: Consumer<ThemeService>(
        builder: (context, themeService, child) {
          return MaterialApp(
            navigatorKey: _navigatorKey,
            debugShowCheckedModeBanner: false,
            theme: AppThemes.light,
            darkTheme: AppThemes.dark,
            themeMode: themeService.themeMode,
            home: Wrapper(),
          );
        },
      ),
    );
  }
}
