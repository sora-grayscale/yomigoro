// The rules of adding works from a file (works.json in a
// .yomigoro-works.zip): the same as core/diary/import.go in Go, both run
// the cases in core/testdata/diary.json. See docs/media-diary.md.

import 'dart:convert';

import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';

/// Version of the file of works to add this app reads
const diaryImportVersion = 1;

const _texts = ['kind', 'title', 'title_reading', 'original_title', 'creators'];
const _entryTexts = ['type', 'date', 'text', 'part', 'place', 'with_whom'];

String _text(DiaryRow row, String key) {
  final value = row[key];
  return value is String ? value : '';
}

/// Reads and checks a file of works to add. The ID of an error is the
/// index of the work in the file.
List<DiaryRow> parseDiaryImport(String text) {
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
  if (version is! int || version != diaryImportVersion) {
    throw const DiaryError(DiaryError.unsupportedVersion);
  }
  final list = top['works'];
  if (list is! List) throw const DiaryError(DiaryError.invalidType);
  final rows = <DiaryRow>[];
  for (var i = 0; i < list.length; i++) {
    final row = list[i];
    if (row is! Map<String, Object?>) {
      throw DiaryError(DiaryError.invalidType, i);
    }
    _check(row, i);
    rows.add(row);
  }
  return rows;
}

void _checkTexts(DiaryRow row, List<String> keys, int i) {
  for (final key in keys) {
    final value = row[key];
    if (value != null && value is! String) {
      throw DiaryError(DiaryError.invalidType, i);
    }
  }
}

void _check(DiaryRow w, int i) {
  _checkTexts(w, _texts, i);
  if (diaryBlank(w['kind'])) throw DiaryError(DiaryError.emptyKind, i);
  if (diaryBlank(w['title'])) throw DiaryError(DiaryError.emptyTitle, i);
  final year = w['year'];
  if (year != null) {
    if (year is! num) throw DiaryError(DiaryError.invalidType, i);
    if (year is! int || year < 1 || year > 9999) {
      throw DiaryError(DiaryError.invalidYear, i);
    }
  }
  final ids = w['external_ids'];
  if (ids != null && (ids is! Map || ids.values.any((v) => v is! String))) {
    throw DiaryError(DiaryError.invalidType, i);
  }
  final cover = w['cover'];
  if (cover != null) {
    if (cover is! String) throw DiaryError(DiaryError.invalidType, i);
    if (diaryBlank(cover)) throw DiaryError(DiaryError.invalidCover, i);
  }
  final wanted = w['wanted'];
  if (wanted != null && wanted is! bool) {
    throw DiaryError(DiaryError.invalidType, i);
  }
  final entries = w['entries'];
  if (entries != null) {
    if (entries is! List) throw DiaryError(DiaryError.invalidType, i);
    for (final e in entries) {
      if (e is! Map<String, Object?>) {
        throw DiaryError(DiaryError.invalidType, i);
      }
      _checkTexts(e, _entryTexts, i);
      final date = _text(e, 'date');
      if (date.isNotEmpty && !validDiaryDate(date)) {
        throw DiaryError(DiaryError.invalidDate, i);
      }
      int? rating;
      try {
        rating = diaryRating(e);
      } on DiaryError catch (error) {
        throw DiaryError(error.code, i);
      }
      var type = _text(e, 'type');
      if (type.isEmpty) type = diaryViewing;
      if (diaryBlank(type)) throw DiaryError(DiaryError.emptyType, i);
      if (type == diaryNote && diaryBlank(e['text']) && rating == null) {
        throw DiaryError(DiaryError.emptyEntry, i);
      }
    }
  }
}

/// What adding a file of works comes to
class DiaryImport {
  const DiaryImport(
      this.works, this.entries, this.covers, this.added, this.known);

  /// Works to save: the new ones, and known ones with fields filled in
  final List<DiaryRow> works;

  /// Entries to add
  final List<DiaryRow> entries;

  /// Covers to keep, by work ID: the name of the image in the archive
  final Map<String, String> covers;

  /// Added works, and ones that were there already
  final int added, known;
}

/// Adds the works of a file ([parseDiaryImport]) to a diary. A work that
/// is there already, by a shared external ID or by its title and year,
/// isn't added again: its entries are, its empty fields are filled in, its
/// cover is replaced. A work without entries gets one undated viewing,
/// unless it's wanted or the known work was seen already.
/// [newId] gives the IDs of the rows made, the work's first; [now] is
/// their time.
DiaryImport mergeDiaryImport(List<DiaryRow> works, List<DiaryRow> entries,
    List<DiaryRow> rows, String Function() newId, String now) {
  final outWorks = <DiaryRow>[];
  final outEntries = <DiaryRow>[];
  final covers = <String, String>{};
  var added = 0, known = 0;
  final seen = <String>{
    for (final e in entries)
      if (_text(e, 'type') == diaryViewing) _text(e, 'work_id'),
  };
  final all = [...works];
  for (final row in rows) {
    final found = _findWork(all, row);
    final String id;
    if (found == null) {
      id = newId();
      final work = <String, Object?>{'id': id, 'created': now, 'updated': now};
      for (final key in _texts) {
        final s = _text(row, key);
        if (!diaryBlank(s)) work[key] = s.trim();
      }
      if (row['year'] != null) work['year'] = row['year'];
      final ids = _externalIds(row);
      if (ids.isNotEmpty) work['external_ids'] = ids;
      if (row['wanted'] == true) work['wanted'] = now;
      all.add(work);
      outWorks.add(work);
      added++;
    } else {
      id = _text(found, 'id');
      known++;
      final filled = _fillWork(found, row, now);
      if (filled != null) outWorks.add(filled);
    }
    final cover = _text(row, 'cover');
    if (cover.isNotEmpty) covers[id] = cover;
    var list = row['entries'] as List?;
    final wanted = row['wanted'] == true;
    if (list == null && !wanted && !seen.contains(id)) {
      list = const [<String, Object?>{}];
    }
    for (final item in list ?? const []) {
      final e = item as Map<String, Object?>;
      final entry = <String, Object?>{
        'id': newId(),
        'work_id': id,
        'type': diaryViewing,
        'created': now,
        'updated': now,
      };
      for (final key in _entryTexts) {
        final s = _text(e, key);
        if (s.isNotEmpty && (key == 'date' || !diaryBlank(s))) entry[key] = s;
      }
      if (e['rating'] != null) entry['rating'] = e['rating'];
      outEntries.add(entry);
      if (entry['type'] == diaryViewing) seen.add(id);
    }
  }
  return DiaryImport(outWorks, outEntries, covers, added, known);
}

/// The external IDs of a row, without blank ones
Map<String, Object?> _externalIds(DiaryRow row) {
  final ids = row['external_ids'];
  return {
    if (ids is Map)
      for (final entry in ids.entries)
        if (entry.key is String &&
            entry.value is String &&
            !diaryBlank(entry.key) &&
            !diaryBlank(entry.value))
          entry.key as String: (entry.value as String).trim(),
  };
}

/// The work a row stands for, if it's there: one with a shared external
/// ID, else one with the same title (or reading, or original title) whose
/// year doesn't differ
DiaryRow? _findWork(List<DiaryRow> works, DiaryRow row) {
  final ids = _externalIds(row);
  for (final w in works) {
    for (final entry in _externalIds(w).entries) {
      if (ids[entry.key] == entry.value) return w;
    }
  }
  final titles = [
    for (final key in const ['title', 'original_title'])
      if (diaryFold(_text(row, key).trim()).isNotEmpty)
        diaryFold(_text(row, key).trim()),
  ];
  final year = row['year'];
  for (final w in works) {
    final y = w['year'];
    if (y is int && year is int && y != year) continue;
    for (final key in const ['title', 'title_reading', 'original_title']) {
      final folded = diaryFold(_text(w, key).trim());
      if (folded.isNotEmpty && titles.contains(folded)) return w;
    }
  }
  return null;
}

/// The known work with the fields the row has and it hasn't, null when
/// there's nothing to fill in
DiaryRow? _fillWork(DiaryRow known, DiaryRow row, String now) {
  DiaryRow? filled;
  DiaryRow change() => filled ??= {...known, 'updated': now};
  for (final key in _texts.skip(1)) {
    final s = _text(row, key);
    if (!diaryBlank(s) && diaryBlank(known[key])) change()[key] = s.trim();
  }
  if (row['year'] != null && known['year'] == null) {
    change()['year'] = row['year'];
  }
  final have = _externalIds(known);
  final merged = {...have};
  for (final entry in _externalIds(row).entries) {
    merged.putIfAbsent(entry.key, () => entry.value);
  }
  if (merged.length > have.length) change()['external_ids'] = merged;
  return filled;
}

/// The largest cover a file of works may carry: a poster of 600 pixels
/// wide is well under it, and the grid shows them smaller
const diaryMaxCoverBytes = 2 << 20;

/// Whether [data] is an image a cover may be: a JPEG, a PNG or a WebP of
/// at most [diaryMaxCoverBytes]. Other formats, and anything larger, are
/// refused rather than kept on the phone for good.
bool validDiaryCover(List<int> data) {
  if (data.isEmpty || data.length > diaryMaxCoverBytes) return false;
  bool starts(List<int> head, [int at = 0]) {
    if (data.length < at + head.length) return false;
    for (var i = 0; i < head.length; i++) {
      if (data[at + i] != head[i]) return false;
    }
    return true;
  }

  return starts(const [0xff, 0xd8, 0xff]) ||
      starts(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) ||
      starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8);
}

/// What a work of a file stands for, shown before it's added
class DiaryImportMatch {
  const DiaryImportMatch(this.known, this.earlier);

  /// The ID of the work of the diary it is, '' for a new one
  final String known;

  /// The place in the file of an earlier work it repeats, -1 for none
  final int earlier;

  @override
  bool operator ==(Object other) =>
      other is DiaryImportMatch &&
      other.known == known &&
      other.earlier == earlier;

  @override
  int get hashCode => Object.hash(known, earlier);

  @override
  String toString() => 'DiaryImportMatch($known, $earlier)';
}

/// For each work of a file ([parseDiaryImport]), which work of the diary
/// it is, or which earlier work of the file it repeats, by the rule of
/// [mergeDiaryImport]
List<DiaryImportMatch> diaryImportMatches(
    List<DiaryRow> works, List<DiaryRow> rows) {
  final out = <DiaryImportMatch>[];
  final all = [...works];
  for (var i = 0; i < rows.length; i++) {
    final known = _findWork(all, rows[i]);
    if (known != null) {
      final place = known['#'];
      out.add(place is int
          ? DiaryImportMatch('', place)
          : DiaryImportMatch(known['id'] as String, -1));
    } else {
      // stands in for the work it would be, with its place
      all.add({...rows[i], '#': i});
      out.add(const DiaryImportMatch('', -1));
    }
  }
  return out;
}
