import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';

/// All that friends are told of a work, as core/diary/share.go has it. It
/// is built anew from the diary, never copied from a row, so that nothing
/// else can come along: not what was felt, where or with whom it was seen,
/// the part, which anything can be written in, or a rating given in a note.
class SharedWork {
  const SharedWork({
    required this.title,
    required this.kind,
    this.year,
    this.wikidata,
    this.viewed = false,
    this.date,
    this.rating,
    this.wanted = false,
  });

  final String title;
  final String kind;
  final int? year;
  final String? wikidata;
  final bool viewed;

  /// Of the newest viewing, as it was written: a day, a month or a year
  final String? date;

  /// 1–50, as in the diary
  final int? rating;
  final bool wanted;

  Map<String, Object> toJson() => {
        'title': title,
        'kind': kind,
        if (year != null) 'year': year!,
        if (wikidata != null) 'wikidata': wikidata!,
        if (viewed) 'viewed': true,
        if (date != null) 'date': date!,
        if (rating != null) 'rating': rating!,
        if (wanted) 'wanted': true,
      };
}

final _item = RegExp(r'^Q[1-9][0-9]{0,11}$');

/// An item of Wikidata, null for anything else
String? diaryItem(Object? id) => id is String && _item.hasMatch(id) ? id : null;

/// Whether a work is kept from friends (友達に見せない). A value that can't
/// be read hides it too.
bool diaryHidden(DiaryRow work) {
  final value = work['private'];
  return value != null && value != false;
}

/// What friends are told on the day [today]: the works seen when [seen] is
/// chosen, and the queue to see when [wanted] is, each saying only what was
/// chosen of it. Works kept from friends and those of other kinds, whose
/// titles can be personal, aren't in it, nor are works only noted, or
/// viewings of days ahead, which are plans.
///
/// Those seen come first, the newest first, then the rest of the queue in
/// its order: an order by anything not shared would tell of it.
List<SharedWork> diaryShare(DiaryFile diary, String today,
        {required bool seen, required bool wanted}) =>
    [
      for (final work
          in diaryShareable(diary, today, seen: seen, wanted: wanted).entries)
        if (!diaryHidden(work.key)) work.value,
    ];

/// The rows of [diaryShare] with what is told of them, those kept from
/// friends too, to choose which are
Map<DiaryRow, SharedWork> diaryShareable(DiaryFile diary, String today,
    {required bool seen, required bool wanted}) {
  if (!seen && !wanted) return const {};
  final byId = {for (final work in diary.works) work['id']: work};
  final queued =
      wanted ? diaryWanted(diary.works, diary.entries) : const <String>[];
  final queue = queued.toSet();
  final newest = <Object?, DiaryRow>{}, rated = <Object?, DiaryRow>{};
  if (seen) {
    for (final entry in diary.entries) {
      final id = entry['work_id'];
      final date = entry['date'];
      if (entry['type'] != diaryViewing ||
          (date is String && date.compareTo(today) > 0)) {
        continue;
      }
      if (newest[id] == null || diaryEntryIsNewer(entry, newest[id]!)) {
        newest[id] = entry;
      }
      if (diaryRating(entry) != null &&
          (rated[id] == null || diaryEntryIsNewer(entry, rated[id]!))) {
        rated[id] = entry;
      }
    }
  }
  final order = [
    for (final entry in diaryTimeline(newest.values)) entry['work_id'],
    for (final id in queued)
      if (newest[id] == null) id,
  ];
  final list = Map<DiaryRow, SharedWork>.identity();
  for (final id in order) {
    final work = byId[id];
    if (work == null || diaryKind(work) == diaryOther) {
      continue;
    }
    final viewing = newest[id];
    final ids = work['external_ids'];
    final year = work['year'];
    final date = viewing?['date'];
    list[work] = SharedWork(
      title: (work['title'] as String).trim(),
      kind: diaryKind(work),
      year: year is num ? year.toInt() : null,
      wikidata: ids is Map ? diaryItem(ids['wikidata']) : null,
      viewed: viewing != null,
      date: date is String && date.isNotEmpty ? date : null,
      rating: rated[id] == null ? null : diaryRating(rated[id]!),
      wanted: queue.contains(id),
    );
  }
  return list;
}

/// What tells [work] of my diary from others, to look for it among those of
/// friends; not to be sent
SharedWork sharedWorkOf(DiaryRow work) {
  final ids = work['external_ids'];
  final year = work['year'];
  return SharedWork(
    title: (work['title'] as String).trim(),
    kind: diaryKind(work),
    year: year is num ? year.toInt() : null,
    wikidata: ids is Map ? diaryItem(ids['wikidata']) : null,
  );
}

/// Whether two works are surely the same: of one item of Wikidata, or, when
/// either has none, of one title and year. Without a year it isn't sure, as
/// titles are used again.
bool sameSharedWork(SharedWork a, SharedWork b) {
  if (a.wikidata != null && b.wikidata != null) return a.wikidata == b.wikidata;
  return a.year != null &&
      a.year == b.year &&
      diaryFold(a.title) == diaryFold(b.title);
}
