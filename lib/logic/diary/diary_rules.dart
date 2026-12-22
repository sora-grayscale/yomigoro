/// The rules of the viewing diary: works such as movies, and dated entries
/// of seeing them and of what was felt. The same rules are in Go
/// (core/diary), both run the cases in core/testdata/diary.json.
/// See docs/media-diary.md.
///
/// Works and entries are JSON objects as they are in the file, so fields
/// this version doesn't know are kept when a row is written back.
library diary_rules;

import 'dart:convert';

import 'package:openreads/logic/diary/diary_text.dart';

typedef DiaryRow = Map<String, Object?>;

/// The diary in a v5 backup archive
const diaryFileName = 'diary.backup';

/// Version of the diary file this app reads and writes
const diaryVersion = 1;

/// The kinds of works, in the order they are shown and offered: 映画 (films,
/// animated ones too), ドラマ (series that aren't animation), アニメ
/// (animated series, OVA and ONA) and そのほか (stage, live and the rest)
const diaryMovie = 'movie';
const diaryDrama = 'drama';
const diaryAnime = 'anime';
const diaryOther = 'other';
const diaryKinds = [diaryMovie, diaryDrama, diaryAnime, diaryOther];

// "series", which v2.13.0-ja.39 gave works found on Wikidata that aren't
// films, before kinds were told apart
const diaryOldSeries = 'series';

/// The kind a work is shown as. Kinds of [diaryKinds] are as they are;
/// "series" is an anime when the work has a MyAnimeList ID, else a drama;
/// any other value, such as one of a later version, is shown as other. The
/// value stored isn't changed by this.
String diaryKind(DiaryRow work) {
  final kind = _text(work, 'kind').trim();
  if (diaryKinds.contains(kind)) return kind;
  if (kind == diaryOldSeries) {
    final ids = work['external_ids'];
    return ids is Map && !diaryBlank(ids['mal']) ? diaryAnime : diaryDrama;
  }
  return diaryOther;
}

/// Whether a work is watched by episodes, so that entries of it aren't
/// counted as seeing it again: dramas and anime
bool diaryEpisodic(DiaryRow work) {
  final kind = diaryKind(work);
  return kind == diaryDrama || kind == diaryAnime;
}

final _coverName = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

/// The name of the picture the user chose as the cover of a work, '' if
/// there is none. A name of another form is taken for none: it would be a
/// path to a file that isn't a cover.
String diaryOwnCover(DiaryRow work) {
  final name = work['cover'];
  return name is String && _coverName.hasMatch(name) ? name : '';
}

/// Entry types this version knows. Other types are kept, and are neither
/// viewings nor notes.
const diaryViewing = 'viewing';
const diaryNote = 'note';

/// A broken rule, with the ID of the record that breaks it. The codes are
/// the same in Go and Dart.
class DiaryError implements Exception {
  const DiaryError(this.code, [this.id]);

  static const invalidJson = 'invalid_json';
  static const unsupportedVersion = 'unsupported_version';
  static const invalidType = 'invalid_type';
  static const invalidId = 'invalid_id';
  static const duplicateId = 'duplicate_id';
  static const emptyKind = 'empty_kind';
  static const emptyTitle = 'empty_title';
  static const invalidYear = 'invalid_year';
  static const invalidTime = 'invalid_time';
  static const unknownWork = 'unknown_work';
  static const emptyType = 'empty_type';
  static const invalidDate = 'invalid_date';
  static const invalidRating = 'invalid_rating';
  static const emptyEntry = 'empty_entry';

  final String code;
  final Object? id;

  @override
  String toString() => 'DiaryError($code, $id)';
}

/// Works and entries of a diary file
class DiaryFile {
  const DiaryFile(this.works, this.entries);

  final List<DiaryRow> works;
  final List<DiaryRow> entries;

  /// Reads and checks a diary file
  static DiaryFile parse(String text) {
    Object? top;
    try {
      top = jsonDecode(text);
    } on FormatException {
      throw const DiaryError(DiaryError.invalidJson);
    }
    if (top is! Map<String, Object?>) {
      throw const DiaryError(DiaryError.invalidType);
    }
    final version = top['version'];
    if (version is! int || version != diaryVersion) {
      throw const DiaryError(DiaryError.unsupportedVersion);
    }
    List<DiaryRow> rows(String key) {
      final list = top as Map<String, Object?>;
      final items = list[key];
      if (items is! List) throw const DiaryError(DiaryError.invalidType);
      return [
        for (final item in items)
          if (item is Map<String, Object?>)
            item
          else
            throw const DiaryError(DiaryError.invalidType),
      ];
    }

    final file = DiaryFile(rows('works'), rows('entries'));
    validateDiary(file.works, file.entries);
    return file;
  }

  String toText() => jsonEncode({
        'version': diaryVersion,
        'works': works,
        'entries': entries,
      });
}

final _idPattern =
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
// the day of the month is checked with validDiaryDate
final _timePattern = RegExp(r'^(\d{4}-(0[1-9]|1[0-2])-\d{2})'
    r'T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d{1,6})?'
    r'(Z|[+-]([01]\d|2[0-3]):[0-5]\d)$');
final _datePattern = RegExp(r'^(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?$');

const _workTexts = [
  'kind',
  'title',
  'title_reading',
  'original_title',
  'creators'
];
const _entryTexts = ['type', 'date', 'text', 'part', 'place', 'with_whom'];

/// Whether [text] has only white space; Dart's trim() counts a byte order
/// mark as one, like core/diary
bool diaryBlank(Object? text) => text is! String || text.trim().isEmpty;

/// Whether [id] is a UUID in lowercase with hyphens
bool validDiaryId(Object? id) => id is String && _idPattern.hasMatch(id);

/// Whether [date] is a day, a month or a year that exists:
/// 2026-12-21, 2026-12 or 2026
bool validDiaryDate(Object? date) {
  if (date is! String) return false;
  final match = _datePattern.firstMatch(date);
  if (match == null) return false;
  final year = int.parse(match[1]!);
  if (match[2] == null) return true;
  final month = int.parse(match[2]!);
  if (month < 1 || month > 12) return false;
  if (match[3] == null) return true;
  final day = int.parse(match[3]!);
  // day 0 of the next month is the last day of this one
  final last = DateTime.utc(year, month + 1, 0).day;
  return day >= 1 && day <= last;
}

DateTime? _parseTime(Object? value) {
  if (value is! String) return null;
  final match = _timePattern.firstMatch(value);
  if (match == null || !validDiaryDate(match[1])) return null;
  return DateTime.tryParse(value);
}

String _text(DiaryRow row, String key) {
  final value = row[key];
  return value is String ? value : '';
}

/// The rating of an entry from 1 to 50 (stars times 10), null without one.
/// Throws for a rating that isn't one.
int? diaryRating(DiaryRow entry) {
  final rating = entry['rating'];
  if (rating == null) return null;
  if (rating is! num) throw DiaryError(DiaryError.invalidType, entry['id']);
  if (rating is! int || rating < 1 || rating > 50) {
    throw DiaryError(DiaryError.invalidRating, entry['id']);
  }
  return rating;
}

void _checkTexts(DiaryRow row, List<String> keys) {
  for (final key in keys) {
    final value = row[key];
    if (value != null && value is! String) {
      throw DiaryError(DiaryError.invalidType, row['id']);
    }
  }
}

void _checkTimes(DiaryRow row) {
  for (final key in const ['created', 'updated']) {
    if (_parseTime(row[key]) == null) {
      throw DiaryError(DiaryError.invalidTime, row['id']);
    }
  }
}

void _checkWork(DiaryRow work) {
  final id = work['id'];
  _checkTexts(work, _workTexts);
  if (diaryBlank(work['kind'])) throw DiaryError(DiaryError.emptyKind, id);
  if (diaryBlank(work['title'])) throw DiaryError(DiaryError.emptyTitle, id);
  final year = work['year'];
  if (year != null) {
    if (year is! num) throw DiaryError(DiaryError.invalidType, id);
    if (year is! int || year < 1 || year > 9999) {
      throw DiaryError(DiaryError.invalidYear, id);
    }
  }
  final externalIds = work['external_ids'];
  if (externalIds != null &&
      (externalIds is! Map || externalIds.values.any((v) => v is! String))) {
    throw DiaryError(DiaryError.invalidType, id);
  }
  final wanted = work['wanted'];
  if (wanted != null && _parseTime(wanted) == null) {
    throw DiaryError(DiaryError.invalidTime, id);
  }
  _checkTimes(work);
}

void _checkEntry(DiaryRow entry, Set<String> works) {
  final id = entry['id'];
  _checkTexts(entry, _entryTexts);
  if (!works.contains(entry['work_id'])) {
    throw DiaryError(DiaryError.unknownWork, id);
  }
  final type = _text(entry, 'type');
  if (diaryBlank(type)) throw DiaryError(DiaryError.emptyType, id);
  final date = _text(entry, 'date');
  if (date.isNotEmpty && !validDiaryDate(date)) {
    throw DiaryError(DiaryError.invalidDate, id);
  }
  final rating = diaryRating(entry);
  if (type == diaryNote && diaryBlank(entry['text']) && rating == null) {
    throw DiaryError(DiaryError.emptyEntry, id);
  }
  _checkTimes(entry);
}

/// Checks works and entries together, the way they are restored.
/// One broken row stops the whole diary.
void validateDiary(List<DiaryRow> works, List<DiaryRow> entries) {
  final ids = <String>{};
  final workIds = <String>{};
  void addId(Object? id) {
    if (!validDiaryId(id)) throw DiaryError(DiaryError.invalidId, id);
    if (!ids.add(id as String)) throw DiaryError(DiaryError.duplicateId, id);
  }

  for (final work in works) {
    addId(work['id']);
    workIds.add(work['id'] as String);
    _checkWork(work);
  }
  for (final entry in entries) {
    addId(entry['id']);
    _checkEntry(entry, workIds);
  }
}

/// Whether entry [a] comes after entry [b]: by date, where undated is the
/// oldest and dates are compared as text, then by the time it was written,
/// then by ID so that the order is always the same.
/// Entries are expected to be valid.
bool diaryEntryIsNewer(DiaryRow a, DiaryRow b) {
  final byDate = _text(a, 'date').compareTo(_text(b, 'date'));
  if (byDate != 0) return byDate > 0;
  final ta = _parseTime(a['created']);
  final tb = _parseTime(b['created']);
  if (ta != null && tb != null && !ta.isAtSameMomentAs(tb)) {
    return ta.isAfter(tb);
  }
  return _text(a, 'id').compareTo(_text(b, 'id')) > 0;
}

/// Entries newest first
List<DiaryRow> diaryTimeline(Iterable<DiaryRow> entries) {
  final sorted = entries.toList();
  sorted.sort((a, b) {
    if (diaryEntryIsNewer(a, b)) return -1;
    if (diaryEntryIsNewer(b, a)) return 1;
    return 0;
  });
  return sorted;
}

/// What's shown for a work, worked out from its entries
class DiarySummary {
  const DiarySummary({
    required this.times,
    required this.rating,
    required this.lastDate,
  });

  /// How many times it was seen
  final int times;

  /// The rating of the newest entry with one
  final int? rating;

  /// The date of the last viewing with a date
  final String? lastDate;

  /// Not seen yet, which isn't the same as wanting to see it
  bool get unseen => times == 0;

  Map<String, Object?> toJSON() => {
        'times': times,
        'unseen': unseen,
        'rating': rating,
        'last_date': lastDate,
      };

  /// The summary of one work from its valid entries
  static DiarySummary of(Iterable<DiaryRow> entries) {
    var times = 0;
    DiaryRow? rated;
    var lastDate = '';
    for (final entry in entries) {
      if (diaryRating(entry) != null &&
          (rated == null || diaryEntryIsNewer(entry, rated))) {
        rated = entry;
      }
      if (entry['type'] != diaryViewing) continue;
      times++;
      final date = _text(entry, 'date');
      if (date.compareTo(lastDate) > 0) lastDate = date;
    }
    return DiarySummary(
      times: times,
      rating: rated == null ? null : diaryRating(rated),
      lastDate: lastDate.isEmpty ? null : lastDate,
    );
  }
}

/// Numbers the viewings of each work, the oldest 1, by entry ID. Notes and
/// entries of unknown types have no number.
Map<String, int> diaryOrdinals(Iterable<DiaryRow> entries) {
  final counts = <String, int>{};
  final numbers = <String, int>{};
  for (final entry in diaryTimeline(entries).reversed) {
    if (entry['type'] != diaryViewing) continue;
    final work = _text(entry, 'work_id');
    final count = (counts[work] ?? 0) + 1;
    counts[work] = count;
    numbers[_text(entry, 'id')] = count;
  }
  return numbers;
}

class _WorkRank {
  _WorkRank(this.id, this.created);

  final String id;
  final DateTime? created;
  DiaryRow? viewing; // the newest, null if unseen
  DiaryRow? entry; // the newest of any type

  int get group => viewing != null
      ? 0
      : entry != null
          ? 1
          : 2;
}

/// The IDs of works as the works list shows them: the last seen first,
/// then the unseen with entries by their newest, then works without
/// entries, the newest made first
List<String> diaryWorkOrder(
    Iterable<DiaryRow> works, Iterable<DiaryRow> entries) {
  final ranks = <String, _WorkRank>{};
  final list = <_WorkRank>[];
  for (final work in works) {
    final rank = _WorkRank(_text(work, 'id'), _parseTime(work['created']));
    ranks[rank.id] = rank;
    list.add(rank);
  }
  for (final entry in entries) {
    final rank = ranks[_text(entry, 'work_id')];
    if (rank == null) continue;
    if (rank.entry == null || diaryEntryIsNewer(entry, rank.entry!)) {
      rank.entry = entry;
    }
    if (entry['type'] == diaryViewing &&
        (rank.viewing == null || diaryEntryIsNewer(entry, rank.viewing!))) {
      rank.viewing = entry;
    }
  }
  int newest(DiaryRow a, DiaryRow b) {
    if (_text(a, 'id') == _text(b, 'id')) return 0;
    return diaryEntryIsNewer(a, b) ? -1 : 1;
  }

  // sort is not stable, so every tie is broken
  list.sort((a, b) {
    if (a.group != b.group) return a.group - b.group;
    if (a.group == 0) {
      final order = newest(a.viewing!, b.viewing!);
      if (order != 0) return order;
    } else if (a.group == 1) {
      final order = newest(a.entry!, b.entry!);
      if (order != 0) return order;
    }
    final ca = a.created, cb = b.created;
    if (ca != null && cb != null && !ca.isAtSameMomentAs(cb)) {
      return ca.isAfter(cb) ? -1 : 1;
    }
    return b.id.compareTo(a.id);
  });
  return [for (final rank in list) rank.id];
}

/// The IDs of the works in the queue to see (観たい), the last put there
/// first. A work is put there at the time it is "wanted", and is out of it
/// once a viewing is written at that time or later, unless the viewing is
/// of a day that was over by then everywhere on Earth: one of years ago,
/// added late, doesn't stop the work from being wanted again.
List<String> diaryWanted(Iterable<DiaryRow> works, Iterable<DiaryRow> entries) {
  final wants = <String, DateTime>{};
  for (final work in works) {
    final at = _parseTime(work['wanted']);
    if (at != null) wants[_text(work, 'id')] = at;
  }
  for (final entry in entries) {
    final id = _text(entry, 'work_id');
    final at = wants[id];
    if (at == null || entry['type'] != diaryViewing) continue;
    final created = _parseTime(entry['created']);
    if (created == null || created.isBefore(at)) continue;
    // local time is 12 hours behind at most
    final day = at
        .toUtc()
        .subtract(const Duration(hours: 12))
        .toIso8601String()
        .substring(0, 10);
    final date = _text(entry, 'date');
    if (date.isEmpty || date.compareTo(day.substring(0, date.length)) >= 0) {
      wants.remove(id);
    }
  }
  return wants.keys.toList()
    ..sort((a, b) {
      final order = wants[b]!.compareTo(wants[a]!);
      return order != 0 ? order : b.compareTo(a);
    });
}

/// Up to [limit] works for the title [typed], by ID. With nothing typed: up
/// to two to see, those wanted before others unseen, then the last seen,
/// then the other unseen. Otherwise works whose title, reading or original
/// title is the text typed come first, then those that start with it, then
/// those that have it, each in [diaryWorkOrder].
List<String> diarySuggest(Iterable<DiaryRow> works, Iterable<DiaryRow> entries,
    String typed, int limit) {
  final order = diaryWorkOrder(works, entries);
  final byId = {for (final work in works) _text(work, 'id'): work};
  final seen = {
    for (final entry in entries)
      if (entry['type'] == diaryViewing) _text(entry, 'work_id'),
  };
  if (limit <= 0) return [];
  final buckets = [<String>[], <String>[], <String>[]];
  final query = diaryFold(typed);
  if (query.isEmpty) {
    buckets[0].addAll({
      ...diaryWanted(works, entries),
      ...order.where((id) => !seen.contains(id)),
    }.take(2));
  }
  for (final id in order) {
    if (query.isEmpty) {
      if (buckets[0].contains(id)) continue;
      if (seen.contains(id)) {
        buckets[1].add(id);
      } else {
        buckets[2].add(id);
      }
      continue;
    }
    var best = -1;
    for (final key in ['title', 'title_reading', 'original_title']) {
      final folded = diaryFold(_text(byId[id]!, key));
      var rank = -1;
      if (folded.isEmpty) {
        rank = -1;
      } else if (folded == query) {
        rank = 0;
      } else if (folded.startsWith(query)) {
        rank = 1;
      } else if (folded.contains(query)) {
        rank = 2;
      }
      if (rank >= 0 && (best < 0 || rank < best)) best = rank;
    }
    if (best >= 0) buckets[best].add(id);
  }
  return [for (final bucket in buckets) ...bucket].take(limit).toList();
}

/// The works whose title, reading or original title is the text [typed],
/// folded, in [diaryWorkOrder]: the works a new title would duplicate
List<String> diarySame(
    Iterable<DiaryRow> works, Iterable<DiaryRow> entries, String typed) {
  final query = diaryFold(typed);
  if (query.isEmpty) return [];
  final byId = {for (final work in works) _text(work, 'id'): work};
  return [
    for (final id in diaryWorkOrder(works, entries))
      if (['title', 'title_reading', 'original_title']
          .any((key) => diaryFold(_text(byId[id]!, key)) == query))
        id,
  ];
}

/// By note ID, the viewing a note is shown under: of the same work and
/// the same day, the newest one written before the note. Notes of a month,
/// a year or no date stand on their own.
Map<String, String> diaryFoldedNotes(Iterable<DiaryRow> entries) {
  final out = <String, String>{};
  for (final note in entries) {
    final date = _text(note, 'date');
    if (note['type'] != diaryNote || date.length != 10) continue;
    final written = _parseTime(note['created']);
    DiaryRow? under;
    for (final viewing in entries) {
      if (viewing['type'] != diaryViewing ||
          _text(viewing, 'date') != date ||
          _text(viewing, 'work_id') != _text(note, 'work_id')) {
        continue;
      }
      final time = _parseTime(viewing['created']);
      if (time != null && written != null && time.isAfter(written)) continue;
      if (under == null || diaryEntryIsNewer(viewing, under)) under = viewing;
    }
    if (under != null) out[_text(note, 'id')] = _text(under, 'id');
  }
  return out;
}

/// The works of a [month] ("2026-12") for a calendar: by day
/// ("2026-12-21") the works with entries of that day, each once, those seen
/// before those only written about, the newest first; and by the month
/// itself those of entries whose day isn't known
Map<String, List<String>> diaryMonth(Iterable<DiaryRow> entries, String month) {
  final days = <String, List<String>>{};
  final sorted = diaryTimeline(entries);
  for (final seen in [true, false]) {
    for (final entry in sorted) {
      final date = _text(entry, 'date');
      if (!date.startsWith(month) || (entry['type'] == diaryViewing) != seen) {
        continue;
      }
      final works = days.putIfAbsent(date, () => []);
      final work = _text(entry, 'work_id');
      if (!works.contains(work)) works.add(work);
    }
  }
  return days;
}

/// The months with entries, the newest first. Entries of a year or no
/// date are in none.
List<String> diaryMonths(Iterable<DiaryRow> entries) => {
      for (final entry in diaryTimeline(entries))
        if (_text(entry, 'date').length >= 7)
          _text(entry, 'date').substring(0, 7),
    }.toList();

/// A work found on Wikidata, not in the diary yet, with the names it has
/// there
class DiaryFoundWork {
  const DiaryFoundWork(this.work, this.names);

  final DiaryRow work;
  final List<String> names;
}

/// A row of works found to list: [found], the index of one of them, or,
/// when it is -1, [work], the ID of the work in the diary of the same item
class DiaryFresh {
  const DiaryFresh.found(this.found) : work = null;
  const DiaryFresh.work(String this.work) : found = -1;

  final int found;
  final String? work;

  Map<String, Object> toJson() =>
      {'found': found, if (work != null) 'work': work!};
}

/// Which of [found] to list under the works of the diary [shown], in their
/// order. One of an item a work of the diary is of (by the "wikidata" of
/// external_ids) is that work, left out when shown or listed already. One
/// with a name (its own, its title, original title or reading) written
/// alike a title, reading or original title of a work shown is left out,
/// as it may be that work, unless that one is of an item of its own.
List<DiaryFresh> diaryFresh(Iterable<DiaryRow> works, Iterable<String> shown,
    List<DiaryFoundWork> found) {
  String? itemOf(DiaryRow work) {
    final ids = work['external_ids'];
    final item = ids is Map ? ids['wikidata'] : null;
    return item is String && item.isNotEmpty ? item : null;
  }

  final byItem = <String, String>{};
  final byId = <String, DiaryRow>{};
  for (final work in works) {
    final item = itemOf(work);
    if (item != null) byItem.putIfAbsent(item, () => _text(work, 'id'));
    byId[_text(work, 'id')] = work;
  }
  final listed = <String>{};
  final names = <String>{};
  for (final id in shown) {
    listed.add(id);
    final work = byId[id] ?? const <String, Object?>{};
    // of an item, it is only that: another of its name is a remake
    if (itemOf(work) != null) continue;
    for (final key in ['title', 'title_reading', 'original_title']) {
      final name = diaryFold(_text(work, key));
      if (name.isNotEmpty) names.add(name);
    }
  }
  final rows = <DiaryFresh>[];
  for (var i = 0; i < found.length; i++) {
    final work = found[i].work;
    final item = itemOf(work);
    final id = item == null ? null : byItem[item];
    if (id != null) {
      if (listed.add(id)) rows.add(DiaryFresh.work(id));
      continue;
    }
    final alike = [
      ...found[i].names,
      for (final key in ['title', 'title_reading', 'original_title'])
        _text(work, key),
    ].any((name) {
      final folded = diaryFold(name);
      return folded.isNotEmpty && names.contains(folded);
    });
    if (!alike) rows.add(DiaryFresh.found(i));
  }
  return rows;
}
