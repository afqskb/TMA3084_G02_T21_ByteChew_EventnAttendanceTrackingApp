import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ConnectivityService {
  static const offline = 'Please be connected to the internet to proceed.';
  static const unconfirmed =
      'Could not confirm the operation. Check your internet connection and refresh before retrying.';
  static Future<void> requireInternet() async {
    // Android is the supported deployment target. Browser CORS prevents this probe.
    if (kIsWeb) return;
    final client = http.Client();
    try {
      final response = await client
          .get(Uri.parse('https://connectivitycheck.gstatic.com/generate_204'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 204) throw const _Offline();
    } catch (_) {
      throw const _Offline();
    } finally {
      client.close();
    }
  }

  static bool isNetwork(Object e) =>
      e is _Offline ||
      (e is FirebaseException &&
          ['network-request-failed', 'unavailable'].contains(e.code));
  static String message(Object e, String fallback) {
    if (isNetwork(e)) return offline;
    if (e is TimeoutException ||
        (e is FirebaseException && e.code == 'deadline-exceeded')) {
      return unconfirmed;
    }
    return fallback;
  }
}

class _Offline implements Exception {
  const _Offline();
  @override
  String toString() => ConnectivityService.offline;
}
