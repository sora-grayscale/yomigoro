/// The rules of the viewing diary: works such as movies, and dated entries
/// of seeing them and of what was felt. The same rules are in Go
/// (core/diary), both run the cases in core/testdata/diary.json.
/// See docs/media-diary.md.
///
/// Works and entries are JSON rows as they are in the backup, so fields
/// this version doesn't know are kept.
library diary_rules;

typedef DiaryRow = Map<String, Object?>;

/// File names of the diary in a v5 backup archive
const diaryWorksFile = 'diary_works.backup';
const diaryEntriesFile = 'diary_entries.backup';

/// A broken rule, with the ID of the record that breaks it. The codes are
/// the same in Go and Dart.
class DiaryError implements Exception {
  const DiaryError(this.code, this.id);

  static const invalidId = 'invalid_id';
  static const duplicateId = 'duplicate_id';
  static const emptyKind = 'empty_kind';
  static const emptyTitle = 'empty_title';
  static const invalidYear = 'invalid_year';
  static const invalidTime = 'invalid_time';
  static const unknownWork = 'unknown_work';
  static const invalidDate = 'invalid_date';
  static const invalidRating = 'invalid_rating';
  static const emptyEntry = 'empty_entry';

  final String code;
  final Object? id;

  @override
  String toString() => 'DiaryError($code, $id)';
}

final _idPattern =
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
final _timePattern = RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$');
final _datePattern = RegExp(r'^(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?$');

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
  if (value is! String || !_timePattern.hasMatch(value)) return null;
  return DateTime.tryParse(value);
}

bool _blank(Object? value) => value is! String || value.trim().isEmpty;

/// The rating of an entry from 1 to 50 (stars times 10), null without one.
/// Throws for a rating that isn't one.
int? diaryRating(DiaryRow entry) {
  final rating = entry['rating'];
  if (rating == null) return null;
  if (rating is! int || rating < 1 || rating > 50) {
    throw DiaryError(DiaryError.invalidRating, entry['id']);
  }
  return rating;
}

/// Checks works and entries together, the way they are restored
void validateDiary(List<DiaryRow> works, List<DiaryRow> entries) {
  final ids = <String>{};
  final workIds = <String>{};
  void addId(Object? id) {
    if (!validDiaryId(id)) throw DiaryError(DiaryError.invalidId, id);
    if (!ids.add(id as String)) throw DiaryError(DiaryError.duplicateId, id);
  }

  void checkTimes(DiaryRow row) {
    for (final key in const ['created', 'updated']) {
      if (_parseTime(row[key]) == null) {
        throw DiaryError(DiaryError.invalidTime, row['id']);
      }
    }
  }

  for (final work in works) {
    final id = work['id'];
    addId(id);
    workIds.add(id as String);
    final year = work['year'];
    if (_blank(work['kind'])) throw DiaryError(DiaryError.emptyKind, id);
    if (_blank(work['title'])) throw DiaryError(DiaryError.emptyTitle, id);
    if (year != null && (year is! int || year < 1800 || year > 9999)) {
      throw DiaryError(DiaryError.invalidYear, id);
    }
    checkTimes(work);
  }

  for (final entry in entries) {
    final id = entry['id'];
    addId(id);
    if (!workIds.contains(entry['work_id'])) {
      throw DiaryError(DiaryError.unknownWork, id);
    }
    final date = entry['date'];
    if (date != null && date != '' && !validDiaryDate(date)) {
      throw DiaryError(DiaryError.invalidDate, id);
    }
    final rating = diaryRating(entry);
    if (entry['experienced'] != true &&
        _blank(entry['text']) &&
        rating == null) {
      throw DiaryError(DiaryError.emptyEntry, id);
    }
    checkTimes(entry);
  }
}

String _date(DiaryRow entry) {
  final date = entry['date'];
  return date is String ? date : '';
}

/// Whether entry [a] comes after entry [b]: by date, where undated is the
/// oldest and dates are compared as text, then by the time it was written,
/// then by ID so that the order is always the same
bool diaryEntryIsNewer(DiaryRow a, DiaryRow b) {
  final byDate = _date(a).compareTo(_date(b));
  if (byDate != 0) return byDate > 0;
  final ta = _parseTime(a['created']);
  final tb = _parseTime(b['created']);
  if (ta != null && tb != null && !ta.isAtSameMomentAs(tb)) {
    return ta.isAfter(tb);
  }
  return (a['id'] as String).compareTo(b['id'] as String) > 0;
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

  /// Not seen yet
  bool get wanted => times == 0;

  Map<String, Object?> toJSON() => {
        'times': times,
        'wanted': wanted,
        'rating': rating,
        'last_date': lastDate,
      };

  static DiarySummary of(Iterable<DiaryRow> entries) {
    var times = 0;
    DiaryRow? rated;
    String? lastDate;
    for (final entry in entries) {
      if (diaryRating(entry) != null &&
          (rated == null || diaryEntryIsNewer(entry, rated))) {
        rated = entry;
      }
      if (entry['experienced'] != true) continue;
      times++;
      final date = _date(entry);
      if (date.isNotEmpty &&
          (lastDate == null || date.compareTo(lastDate) > 0)) {
        lastDate = date;
      }
    }
    return DiarySummary(
      times: times,
      rating: rated == null ? null : diaryRating(rated),
      lastDate: lastDate,
    );
  }
}
