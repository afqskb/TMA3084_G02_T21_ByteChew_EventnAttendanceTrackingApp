import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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
  Future _loadUserInterests() async {
    final interests = <String>{};
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return interests;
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
    } catch (_) {}
    return interests;
  }

  Map buildContextPayload({
    required String query,
    required List events,
    required String userRole,
    required Set interests,
  }) {
    final cleanQuery = query.trim();
    final compactEvents = [];
    for (final raw in events) {
      final e = Map.from(raw as Map);
      compactEvents.add({
        'id': e['id'],
        'title': e['title'],
        'category': e['category'],
        'locationName': e['locationName'],
        'date': e['date'],
        'description': e['description'],
      });
    }

    final interestList = interests.toList();
    final prompt = [
      'Sort events for a ByteChew user.',
      'User role: $userRole',
      'User interests: ${interestList.isEmpty ? 'none' : interestList.join(', ')}',
      'Typed request: ${cleanQuery.isEmpty ? 'sort by interests' : cleanQuery}',
    ].join('\n');

    return {
      'prompt': prompt,
      'query': cleanQuery,
      'userRole': userRole,
      'interests': interestList,
      'events': compactEvents,
    };
  }

  Future searchEventsWithMeta({
    required String query,
    required List events,
    required String userRole,
    Future Function(Map payload)? remoteRanker,
  }) async {
    final interests = await _loadUserInterests() as Set;
    final payload = buildContextPayload(
      query: query,
      events: events,
      userRole: userRole,
      interests: interests,
    );

    if (remoteRanker != null) {
      try {
        final aiSorted = await remoteRanker(payload);
        if (aiSorted != null && aiSorted.isNotEmpty) {
          return AISearchResult(events: aiSorted, usedFallback: false);
        }
      } catch (_) {}
    }

    final ranked = rankByInterestsAndQuery(
      events: events,
      query: query,
      interests: interests,
    );
    return AISearchResult(
      events: ranked,
      usedFallback: remoteRanker != null,
      notice: remoteRanker != null
          ? 'AI is unavailable — sorted using your interests and request.'
          : null,
    );
  }

  Future searchEvents({
    required String query,
    required List events,
    required String userRole,
  }) async {
    final res = await searchEventsWithMeta(
      query: query,
      events: events,
      userRole: userRole,
    ) as AISearchResult;
    return res.events;
  }

  List rankByInterestsAndQuery({
    required List events,
    required String query,
    required Set interests,
  }) {
    final terms = [];
    for (final part in query.toLowerCase().split(RegExp(r'\s+'))) {
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) {
        terms.add(trimmed);
      }
    }

    int scoreEvent(Map e) {
      final title = (e['title'] ?? '').toString().toLowerCase();
      final category = (e['category'] ?? '').toString().toLowerCase();
      final desc = (e['description'] ?? '').toString().toLowerCase();
      final venue = (e['locationName'] ?? '').toString().toLowerCase();
      var score = 0;

      for (final interest in interests) {
        final key = interest.toString().toLowerCase();
        if (category.contains(key)) score += 6;
        if (title.contains(key)) score += 4;
        if (desc.contains(key) || venue.contains(key)) score += 2;
      }

      for (final term in terms) {
        final key = term.toString().toLowerCase();
        if (title.contains(key)) score += 8;
        if (category.contains(key)) score += 6;
        if (venue.contains(key)) score += 4;
        if (desc.contains(key)) score += 3;
      }
      return score;
    }

    final indexed = [];
    for (var i = 0; i < events.length; i++) {
      indexed.add({'index': i, 'event': events[i]});
    }

    indexed.sort((a, b) {
      final mapA = a as Map;
      final mapB = b as Map;
      final sa = scoreEvent(Map.from(mapA['event'] as Map));
      final sb = scoreEvent(Map.from(mapB['event'] as Map));
      if (sa != sb) return sb.compareTo(sa);
      return (mapA['index'] as int).compareTo(mapB['index'] as int);
    });

    final sorted = [];
    for (final item in indexed) {
      sorted.add((item as Map)['event']);
    }
    return sorted;
  }
}