import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'event_expiry.dart';

class AISearchResult {
  AISearchResult({
    required this.events,
    required this.usedFallback,
    this.notice,
  });

  final List events;
  final bool usedFallback;
  final String? notice;
}

class AISearchService {
  AISearchService() : _testUid = null, _testInterests = null;

  @visibleForTesting
  AISearchService.forTesting({
    required String uid,
    required Set<String> interests,
  }) : _testUid = uid,
       _testInterests = interests;

  final String? _testUid;
  final Set<String>? _testInterests;

  String? get _currentUid => _testUid ?? FirebaseAuth.instance.currentUser?.uid;

  // Flash-Lite is designed for fast, high-throughput tasks.
  static const String _modelName = 'gemini-3.5-flash-lite';

  // Keep the timeout required by the SRS.
  static const Duration _requestTimeout = Duration(seconds: 5);

  // Client-side safeguards; server-side quotas must be enforced separately.
  static const int _dailyLimit = 20;
  static const Duration _cacheLifetime = Duration(minutes: 15);

  static final _cache = <String, (DateTime, List<String>)>{};

  static Future<void> _quotaQueue = Future<void>.value();

  Future<bool> _reserveRequest(String uid) {
    final result = Completer<bool>();

    _quotaQueue = _quotaQueue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final now = DateTime.now().toUtc();
        final day = now.toIso8601String().substring(0, 10);
        final key = 'ai_search_quota_${uid}_$day';

        final count = prefs.getInt(key) ?? 0;

        if (count >= _dailyLimit) {
          result.complete(false);
          return;
        }

        result.complete(await prefs.setInt(key, count + 1));
      } catch (_) {
        result.complete(false);
      }
    });

    return result.future;
  }

  List _chronological(List events) {
    final indices = List<int>.generate(events.length, (i) => i);

    DateTime? dateOf(dynamic event) =>
        event is Map ? parseEventDate(event['date']) : null;

    indices.sort((a, b) {
      final first = dateOf(events[a]);
      final second = dateOf(events[b]);

      if (first == null && second != null) {
        return 1;
      }

      if (first != null && second == null) {
        return -1;
      }

      final order = first == null || second == null
          ? 0
          : first.compareTo(second);

      return order == 0 ? a.compareTo(b) : order;
    });

    return indices.map((i) => events[i]).toList();
  }

  List _restoreEvents(List events, List ranked) {
    final byId = <String, dynamic>{};

    for (final event in events) {
      if (event is! Map) {
        throw const FormatException('Invalid event');
      }

      final id = event['id']?.toString() ?? '';

      if (id.isEmpty || byId.containsKey(id)) {
        throw const FormatException('Missing or duplicate event ID');
      }

      byId[id] = event;
    }

    final seen = <String>{};
    final restored = <dynamic>[];

    for (final item in ranked) {
      final id = item is Map ? item['id'] : item;

      if (id is! String || !byId.containsKey(id) || !seen.add(id)) {
        throw const FormatException('Invalid ranking ID');
      }

      restored.add(byId[id]);
    }

    if (seen.length != byId.length) {
      throw const FormatException('Incomplete ranking');
    }

    return restored;
  }

  Future<Set<String>> _loadUserInterests() async {
    // Use isolated interests only during automated testing.
    if (_testInterests != null) {
      return _testInterests;
    }

    final interests = <String>{};
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return interests;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('byteChew')
          .doc(user.uid)
          .get();

      final raw = doc.data()?['interests'];

      if (raw is Iterable) {
        for (final item in raw) {
          final cleaned = item.toString().trim().toLowerCase();

          if (cleaned.isNotEmpty) {
            interests.add(cleaned);
          }
        }
      }
    } catch (error) {
      // Interest lookup is optional.
      debugPrint('AI search: unable to load user interests: $error');
    }

    return interests;
  }

  String _redact(String text) => text
      .replaceAll(
        RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false),
        '[redacted]',
      )
      .replaceAll(RegExp(r'\b\d{6,}\b'), '[redacted]')
      .replaceAll(RegExp(r'\+?\d[\d ()-]{7,}\d'), '[redacted]');

  Map<String, dynamic> buildContextPayload({
    required String query,
    required List events,
    required String userRole,
    required Set<String> interests,
  }) {
    final cleanQuery = _redact(query.trim());

    final compactEvents = <Map<String, dynamic>>[];

    for (final raw in events) {
      if (raw is! Map) {
        continue;
      }

      final event = Map<String, dynamic>.from(raw);
      final rawDate = event['date'];

      final String dateValue = rawDate is Timestamp
          ? rawDate.toDate().toIso8601String()
          : (rawDate?.toString() ?? '');

      // Only public event information is sent to Gemini.
      compactEvents.add({
        'id': event['id']?.toString() ?? '',
        'title': _redact(event['title']?.toString() ?? ''),
        'category': _redact(event['category']?.toString() ?? ''),
        'locationName': _redact(event['locationName']?.toString() ?? ''),
        'date': dateValue,

        // Omit free-form descriptions to reduce
        // disclosure of contact details.
      });
    }

    return {
      'query': cleanQuery,
      'interests': interests.map(_redact).toList()..sort(),
      'events': compactEvents,
    };
  }

  /// Sends the available event list and search context to Gemini.
  /// Gemini can only reorder IDs from the supplied list.
  Future<List> rankWithGemini(Map payload) async {
    final events = (payload['events'] as List?) ?? const [];

    if (events.isEmpty) {
      return <dynamic>[];
    }

    final eventIds = <String>[];

    for (final event in events) {
      if (event is Map) {
        final id = event['id']?.toString() ?? '';

        if (id.isNotEmpty && !eventIds.contains(id)) {
          eventIds.add(id);
        }
      }
    }

    if (eventIds.isEmpty) {
      return <dynamic>[];
    }

    final prompt =
        '''
You are the event-sorting assistant for ByteChew, a university event application.

Rank ONLY the events provided in the JSON data below.

Use the user's typed request first, then saved interests as additional context.
Consider title, category, venue, and date.

Rules:
- Never invent or modify events.
- Only return IDs from the supplied list.
- Return every supplied event ID exactly once.
- Order IDs from most relevant to least relevant.
- For broad requests, use saved interests and general relevance.

Return ONLY a valid JSON array of event ID strings.

Search context and available events:
${jsonEncode(payload)}
''';

    // Limit output size because only event IDs are required.
    final generationConfig = GenerationConfig(maxOutputTokens: 2048);

    final model = FirebaseAI.googleAI().generativeModel(
      model: _modelName,
      generationConfig: generationConfig,
    );

    final requestTimer = Stopwatch()..start();

    final request = model.generateContent([Content.text(prompt)]);

    // Continue observing the original request after a timeout.
    request.then<void>(
      (lateResponse) {
        requestTimer.stop();

        debugPrint(
          'AI search: Gemini request completed after '
          '${requestTimer.elapsedMilliseconds}ms; '
          'response characters: ${lateResponse.text?.length ?? 0}',
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        requestTimer.stop();

        debugPrint(
          'AI search: Gemini request failed after '
          '${requestTimer.elapsedMilliseconds}ms: $error',
        );
      },
    );

    debugPrint(
      'AI search: sending Gemini request; '
      'model: $_modelName; '
      'events: ${events.length}; '
      'prompt characters: ${prompt.length}',
    );

    final response = await request.timeout(_requestTimeout);

    final responseText = response.text?.trim();

    if (responseText == null || responseText.isEmpty) {
      throw StateError('Gemini returned an empty response.');
    }

    final cleaned = responseText
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();

    final decoded = jsonDecode(cleaned);

    final dynamic rawIds;

    if (decoded is List) {
      rawIds = decoded;
    } else if (decoded is Map && decoded['eventIds'] is List) {
      rawIds = decoded['eventIds'];
    } else {
      throw FormatException('Gemini did not return a JSON array of event IDs.');
    }

    return _restoreEvents(events, rawIds as List);
  }

  Future<AISearchResult> searchEventsWithMeta({
    required String query,
    required List events,
    required String userRole,
    Future Function(Map payload)? remoteRanker,
  }) async {
    if (events.isEmpty) {
      return AISearchResult(events: [], usedFallback: false);
    }

    final uid = _currentUid;

    if (remoteRanker == null) {
      Set<String> interests = {};

      try {
        interests = await _loadUserInterests().timeout(_requestTimeout);
      } catch (_) {}

      return AISearchResult(
        events: rankByInterestsAndQuery(
          events: events,
          query: query,
          interests: interests,
        ),
        usedFallback: false,
      );
    }

    final timer = Stopwatch()..start();

    try {
      return await (() async {
        final interests = await _loadUserInterests();

        final payload = buildContextPayload(
          query: query,
          events: events,
          userRole: userRole,
          interests: interests,
        );

        // Keep account identifiers local.
        final key = jsonEncode([uid, payload]);

        final now = DateTime.now();

        _cache.removeWhere((_, value) => !value.$1.isAfter(now));

        final cached = _cache[key];

        if (_currentUid != uid) {
          throw StateError('Account changed');
        }

        if (cached != null) {
          return AISearchResult(
            events: _restoreEvents(events, cached.$2),
            usedFallback: false,
          );
        }

        if (!await _reserveRequest(uid ?? 'guest')) {
          throw StateError('Daily AI request limit reached');
        }

        if (_currentUid != uid) {
          throw StateError('Account changed');
        }

        if (timer.elapsed >= _requestTimeout) {
          throw TimeoutException('AI search deadline reached');
        }

        final ranked = await remoteRanker(payload);

        if (ranked is! List) {
          throw const FormatException('Invalid ranking');
        }

        final restored = _restoreEvents(events, ranked);

        if (_currentUid != uid) {
          throw StateError('Account changed');
        }

        if (_cache.length >= 50) {
          _cache.remove(_cache.keys.first);
        }

        _cache[key] = (
          DateTime.now().add(_cacheLifetime),
          restored.map((event) => (event as Map)['id'].toString()).toList(),
        );

        return AISearchResult(events: restored, usedFallback: false);
      })().timeout(_requestTimeout);
    } catch (error) {
      debugPrint('AI search: using chronological fallback: $error');

      return AISearchResult(
        events: _chronological(events),
        usedFallback: true,
        notice: 'AI sorting is unavailable. Events are sorted by date instead.',
      );
    }
  }

  Future<List> searchEvents({
    required String query,
    required List events,
    required String userRole,
  }) async {
    final result = await searchEventsWithMeta(
      query: query,
      events: events,
      userRole: userRole,
      remoteRanker: rankWithGemini,
    );

    return result.events;
  }

  List rankByInterestsAndQuery({
    required List events,
    required String query,
    required Set<String> interests,
  }) {
    final terms = <String>[];

    for (final part in query.toLowerCase().split(RegExp(r'\s+'))) {
      final trimmed = part.trim();

      if (trimmed.isNotEmpty) {
        terms.add(trimmed);
      }
    }

    int scoreEvent(Map event) {
      final title = (event['title'] ?? '').toString().toLowerCase();

      final category = (event['category'] ?? '').toString().toLowerCase();

      final description = (event['description'] ?? '').toString().toLowerCase();

      final venue = (event['locationName'] ?? '').toString().toLowerCase();

      var score = 0;

      for (final interest in interests) {
        final key = interest.toLowerCase();

        if (category.contains(key)) {
          score += 6;
        }

        if (title.contains(key)) {
          score += 4;
        }

        if (description.contains(key) || venue.contains(key)) {
          score += 2;
        }
      }

      for (final term in terms) {
        if (title.contains(term)) {
          score += 8;
        }

        if (category.contains(term)) {
          score += 6;
        }

        if (venue.contains(term)) {
          score += 4;
        }

        if (description.contains(term)) {
          score += 3;
        }
      }

      return score;
    }

    events = _chronological(events);

    final indexed = <Map<String, dynamic>>[];

    for (var i = 0; i < events.length; i++) {
      indexed.add({'index': i, 'event': events[i]});
    }

    indexed.sort((a, b) {
      final eventA = Map.from(a['event'] as Map);
      final eventB = Map.from(b['event'] as Map);

      final scoreA = scoreEvent(eventA);
      final scoreB = scoreEvent(eventB);

      if (scoreA != scoreB) {
        return scoreB.compareTo(scoreA);
      }

      return (a['index'] as int).compareTo(b['index'] as int);
    });

    return indexed.map((item) => item['event']).toList();
  }
}
