import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? parseEventDate(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is! String) return null;
  final text = value.trim().replaceFirst(' ', 'T');
  if (text.isEmpty) return null;
  final hasZone = RegExp(
    r'(Z|[+-]\d{2}:?\d{2})$',
    caseSensitive: false,
  ).hasMatch(text);
  return DateTime.tryParse(hasZone ? text : '$text+08:00');
}

bool hasEventEnded(Map<String, dynamic> event) {
  final end = parseEventDate(event['endDate']);
  return end != null && !DateTime.now().isBefore(end);
}

bool isActiveEvent(Map<String, dynamic> event) {
  final status = (event['status'] ?? '').toString().trim().toLowerCase();
  return status == 'published' &&
      event['cancelled'] != true &&
      event['isCancelled'] != true &&
      !hasEventEnded(event);
}
