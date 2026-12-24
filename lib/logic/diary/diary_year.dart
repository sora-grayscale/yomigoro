import 'package:openreads/logic/diary/diary_rules.dart';

/// What was seen of a kind of works: [works], each once, and [viewings],
/// which are of episodes for dramas and anime
class DiaryKindSeen {
  DiaryKindSeen(this.kind);

  final String kind;
  int works = 0;
  int viewings = 0;

  Map<String, Object?> toJSON() =>
      {'kind': kind, 'works': works, 'viewings': viewings};
}

/// What was seen in a year. The same rules are in Go (core/diary/year.go).
class DiaryYear {
  DiaryYear._();

  /// Those seen, in the order of [diaryKinds]
  final kinds = <DiaryKindSeen>[];

  /// The viewings of each month from January, those whose month is known
  final months = List.filled(12, 0);

  /// The works seen that were given a rating, by ID, the best first, then
  /// the last seen
  final rated = <MapEntry<String, int>>[];

  Map<String, Object?> toJSON() => {
        'kinds': [for (final kind in kinds) kind.toJSON()],
        'months': months,
        'rated': [
          for (final work in rated) {'work': work.key, 'rating': work.value},
        ],
      };

  /// What was seen in [year] ("2026"), or at any time when it is "", with
  /// the viewings of no date. The rating of a work is that of the newest
  /// entry with one in the year, a note too. Entries are expected to be
  /// valid.
  static DiaryYear of(
      Iterable<DiaryRow> works, Iterable<DiaryRow> entries, String year) {
    final kinds = {for (final work in works) work['id']: diaryKind(work)};
    final seen = DiaryYear._();
    final count = <String, DiaryKindSeen>{};
    final ratings = <String, int>{};
    final order = <String>{};
    for (final entry in diaryTimeline(entries)) {
      final date = entry['date'] as String? ?? '';
      final id = entry['work_id'];
      final kind = kinds[id];
      if (!date.startsWith(year) || id is! String || kind == null) continue;
      final rating = diaryRating(entry);
      if (rating != null) ratings.putIfAbsent(id, () => rating);
      if (entry['type'] != diaryViewing) continue;
      final counted = count.putIfAbsent(kind, () => DiaryKindSeen(kind));
      counted.viewings++;
      if (order.add(id)) counted.works++;
      if (date.length >= 7) seen.months[int.parse(date.substring(5, 7)) - 1]++;
    }
    for (final kind in diaryKinds) {
      if (count[kind] != null) seen.kinds.add(count[kind]!);
    }
    final last = order.toList();
    // the sort of a list doesn't keep the order of equals
    final place = {for (var i = 0; i < last.length; i++) last[i]: i};
    seen.rated.addAll([
      for (final id in last)
        if (ratings[id] != null) MapEntry(id, ratings[id]!),
    ]..sort((a, b) => a.value != b.value
        ? b.value - a.value
        : place[a.key]! - place[b.key]!));
    return seen;
  }
}

/// The years with viewings, the newest first
List<String> diaryYears(Iterable<DiaryRow> entries) => {
      for (final entry in diaryTimeline(entries))
        if (entry['type'] == diaryViewing && !diaryBlank(entry['date']))
          (entry['date'] as String).substring(0, 4),
    }.toList();

/// The days something was seen on, of the entries whose day is known
Iterable<DateTime> daysSeen(DiaryFile diary) sync* {
  for (final entry in diary.entries) {
    final date = entry['date'];
    if (entry['type'] != diaryViewing || date is! String) continue;
    // a month or a year alone is no day
    if (date.length != 10) continue;
    final day = DateTime.tryParse(date);
    if (day != null) yield day;
  }
}
