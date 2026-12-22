import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/connectivity_service.dart';

void main() {
  group('Connectivity Tests', () {
    test('Network failure is detected', () {
      final error = FirebaseException(
        plugin: 'firebase_auth',
        code: 'network-request-failed',
      );

      expect(ConnectivityService.isNetwork(error), isTrue);
    });

    test('Unavailable Firebase service is detected', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );

      expect(ConnectivityService.isNetwork(error), isTrue);
    });

    test('Permission denied is not a network error', () {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );

      expect(ConnectivityService.isNetwork(error), isFalse);
    });

    test('Network failure returns offline message', () {
      final error = FirebaseException(
        plugin: 'firebase_auth',
        code: 'network-request-failed',
      );

      expect(
        ConnectivityService.message(error, 'Error'),
        ConnectivityService.offline,
      );
    });

    test('Timeout returns unconfirmed message', () {
      expect(
        ConnectivityService.message(
          TimeoutException('Request timed out'),
          'Error',
        ),
        ConnectivityService.unconfirmed,
      );
    });

    test('Unknown error returns fallback message', () {
      expect(
        ConnectivityService.message(
          Exception('Unknown error'),
          'Something went wrong',
        ),
        'Something went wrong',
      );
    });
  });
}
