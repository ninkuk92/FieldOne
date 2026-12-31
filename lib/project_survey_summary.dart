import 'dart:convert';

/// Counts survey groups, not individual repair rows. Invalid data is surfaced
/// as unknown instead of being silently presented as zero.
int? countStoredSurveyGroups(String? raw) {
  if (raw == null || raw.isEmpty) return 0;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['items'] is! List) return null;
    final groups = <String>{};
    for (final item in decoded['items'] as List) {
      if (item is! Map) return null;
      final number = (item['surveyNo'] as String? ?? '').trim();
      final id = (item['id'] as String? ?? '').trim();
      if (number.isEmpty && id.isEmpty) return null;
      groups.add(number.isNotEmpty ? 'number:$number' : 'id:$id');
    }
    return groups.length;
  } catch (_) {
    return null;
  }
}
