import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/services/ai_search.dart';

void main() {
  final service = AISearchService();

  final events = [
    {
      'id': '1',
      'title': 'Technology Workshop',
      'category': 'Technology',
      'date': '2026-12-25T10:00:00+08:00',
      'description': 'Learn programming',
      'locationName': 'Faculty Hall',
    },
    {
      'id': '2',
      'title': 'Football Tournament',
      'category': 'Sports',
      'date': '2026-12-24T10:00:00+08:00',
      'description': 'University football competition',
      'locationName': 'Sports Centre',
    },
  ];

  group('AI Search Tests', () {
    test('Search ranks relevant events first', () {
      final result = service.rankByInterestsAndQuery(
        events: events,
        query: 'technology',
        interests: {},
      );

      expect(result.first['id'], '1');
    });

    test('User interests influence event ranking', () {
      final result = service.rankByInterestsAndQuery(
        events: events,
        query: '',
        interests: {'Sports'},
      );

      expect(result.first['id'], '2');
    });

    test('Search is case insensitive', () {
      final result = service.rankByInterestsAndQuery(
        events: events,
        query: 'FOOTBALL',
        interests: {},
      );

      expect(result.first['id'], '2');
    });

    test('Empty event list returns empty results', () {
      final result = service.rankByInterestsAndQuery(
        events: [],
        query: 'technology',
        interests: {},
      );

      expect(result, isEmpty);
    });

    test('Events are sorted by date when no interest is given', () {
      final result = service.rankByInterestsAndQuery(
        events: events,
        query: '',
        interests: {},
      );

      expect(result.first['id'], '2');
    });

    test('AI request contains the user query and event data', () {
      final payload = service.buildContextPayload(
        query: 'technology workshop',
        events: events,
        userRole: 'student',
        interests: {'Technology'},
      );

      expect(payload['query'], 'technology workshop');
      expect(payload['events'], hasLength(2));
      expect(payload['interests'], contains('Technology'));
    });

    test('Personal email address is redacted', () {
      final payload = service.buildContextPayload(
        query: 'Contact student@example.com',
        events: events,
        userRole: 'student',
        interests: {},
      );

      expect(payload['query'], contains('[redacted]'));
      expect(payload['query'], isNot(contains('student@example.com')));
    });
  });
}
