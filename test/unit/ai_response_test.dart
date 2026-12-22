import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:event_tracking_app/services/ai_search.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AISearchService service;
  int accountNumber = 0;

  final events = [
    {
      'id': 'event001',
      'title': 'Technology Workshop',
      'category': 'Technology',
      'date': '2026-12-26T10:00:00+08:00',
    },
    {
      'id': 'event002',
      'title': 'Sports Tournament',
      'category': 'Sports',
      'date': '2026-12-25T10:00:00+08:00',
    },
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});

    service = AISearchService.forTesting(
      uid: 'test-account-${accountNumber++}',
      interests: {'Technology'},
    );
  });

  group('AI Response Handling Tests', () {
    test('Valid AI response returns ranked events', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async => ['event001', 'event002'],
      );

      expect(result.usedFallback, isFalse);
      expect(result.events.first['id'], 'event001');
    });

    test('Unknown event ID triggers fallback', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async => ['invalid-id', 'event002'],
      );

      expect(result.usedFallback, isTrue);
      expect(result.events.first['id'], 'event002');
    });

    test('Duplicate event ID triggers fallback', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async => ['event001', 'event001'],
      );

      expect(result.usedFallback, isTrue);
    });

    test('Incomplete AI ranking triggers fallback', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async => ['event001'],
      );

      expect(result.usedFallback, isTrue);
      expect(result.events.length, 2);
    });

    test('AI timeout triggers chronological fallback', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async {
          throw TimeoutException('Simulated timeout');
        },
      );

      expect(result.usedFallback, isTrue);
      expect(result.events.first['id'], 'event002');
      expect(result.notice, isNotNull);
    });

    test('AI exception triggers fallback', () async {
      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: (_) async {
          throw Exception('Simulated API failure');
        },
      );

      expect(result.usedFallback, isTrue);
      expect(result.events.length, 2);
    });

    test('Repeated search uses cached result', () async {
      int requestCount = 0;

      Future<List<String>> ranker(Map payload) async {
        requestCount++;

        return ['event001', 'event002'];
      }

      await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: ranker,
      );

      await service.searchEventsWithMeta(
        query: 'technology',
        events: events,
        userRole: 'student',
        remoteRanker: ranker,
      );

      expect(requestCount, 1);
    });

    test('Empty event list skips AI request', () async {
      int requestCount = 0;

      final result = await service.searchEventsWithMeta(
        query: 'technology',
        events: [],
        userRole: 'student',
        remoteRanker: (_) async {
          requestCount++;
          return [];
        },
      );

      expect(result.events, isEmpty);
      expect(requestCount, 0);
    });
  });
}
