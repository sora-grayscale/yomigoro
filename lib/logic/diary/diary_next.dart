import 'package:openreads/logic/diary/diary_rules.dart';

/// Going on with a series (続きから), as core/diary/next.go has it; both are
/// checked with core/testdata/diary.json

final _episodeJa = RegExp(
    r'^((?:第?[0-9]{1,3}(?:期|シーズン)|(?:シーズン|[Ss]eason) ?[0-9]{1,3}|[Ss][0-9]{1,3}) ?)?'
    r'(?:(第?)([0-9]{1,4})[話回]? ?(?:〜|~|-|–|から) ?)?(第?)([0-9]{1,4})([話回])$');
final _episodeEn = RegExp(
    r'^([Ss][0-9]{1,3} ?[Ee]|[Ee][Pp]\.? ?|[Ee]pisode ?|#)([0-9]{1,4})$');

String _after(String digits) {
  final number = int.parse(digits);
  if (number >= 9999) return '';
  return '${number + 1}'.padLeft(digits.length, '0');
}

/// The part after [part], to offer as the next: 第17話 after 第16話, 4話
/// after 1〜3話, S2E4 after S2E3, 後編 after 前編. It is empty for a part
/// that isn't wholly understood, as a wrong one would be written in the
/// diary with one press, and after a last one (最終話).
String diaryNextPart(String part) {
  final text = String.fromCharCodes([
    for (final c in part.runes)
      if (c >= 0xff01 && c <= 0xff5e)
        c - 0xfee0
      else if (c == 0x3000)
        0x20
      else
        c
  ]).trim();
  if (text == '前編') return '後編';
  final ja = _episodeJa.firstMatch(text);
  if (ja != null) {
    // S210〜12話: where the season ends can't be told
    final season = ja[1];
    if (season != null &&
        RegExp(r'[0-9]$').hasMatch(season) &&
        (ja[3] != null ? ja[2]! : ja[4]!).isEmpty) {
      return '';
    }
    final first = ja[3];
    if (first != null && int.parse(first) >= int.parse(ja[5]!)) return '';
    final next = _after(ja[5]!);
    if (next.isEmpty) return '';
    // 第1〜3話 has its 第 at the first
    final mark = ja[4]!.isEmpty ? ja[2] ?? '' : ja[4]!;
    return '${ja[1] ?? ''}$mark$next${ja[6]}';
  }
  final en = _episodeEn.firstMatch(text);
  if (en != null) {
    final next = _after(en[2]!);
    if (next.isNotEmpty) return '${en[1]}$next';
  }
  return '';
}

DiaryRow? _newestViewing(Iterable<DiaryRow> entries, String today) {
  DiaryRow? newest;
  for (final entry in entries) {
    if (entry['type'] != diaryViewing) continue;
    if (newest == null || diaryEntryIsNewer(entry, newest)) newest = entry;
  }
  // one logged today would be older than it, and the same part offered again
  if ('${newest?['date'] ?? ''}'.compareTo(today) > 0) return null;
  return newest;
}

String _partOf(DiaryRow? entry) {
  final part = entry?['part'];
  return part is String ? diaryNextPart(part) : '';
}

/// The part to offer for a work watched by episodes, of its [entries]: the
/// one after its newest viewing, empty when that can't be told. Only that
/// one is read, as an older one may lead to an episode already seen.
/// Someone who starts again from 第1話 is so offered 第2話. Nothing is offered
/// while the newest viewing is of a day after [today].
String diaryNext(DiaryRow work, Iterable<DiaryRow> entries, String today) =>
    diaryEpisodic(work)
        ? _partOf(_newestViewing(
            entries.where((entry) => entry['work_id'] == work['id']), today))
        : '';

/// A work to go on with, and the part to offer
class DiaryGoing {
  const DiaryGoing(this.id, this.part);

  final String id;
  final String part;
}

/// How many days after its last viewing a work is still gone on with
const diaryGoingDays = 30;

DateTime? _day(Object? date) {
  if (date is! String || date.length != 10) return null;
  final day = DateTime.tryParse('${date}T00:00:00Z');
  // 2026-02-30 is no day
  return day != null && day.toIso8601String().startsWith(date) ? day : null;
}

/// The works to go on with on the day [today] ("2026-12-22"), the last seen
/// first: those with a next part whose newest viewing is of a known day not
/// over [diaryGoingDays] ago.
List<DiaryGoing> diaryContinuing(
    Iterable<DiaryRow> works, Iterable<DiaryRow> entries, String today) {
  final day = _day(today);
  if (day == null) return const [];
  final byWork = <Object?, List<DiaryRow>>{};
  for (final entry in entries) {
    byWork.putIfAbsent(entry['work_id'], () => []).add(entry);
  }
  final last = <String, DiaryRow>{};
  final going = <DiaryGoing>[];
  for (final work in works) {
    if (!diaryEpisodic(work)) continue;
    final newest = _newestViewing(byWork[work['id']] ?? const [], today);
    final part = _partOf(newest);
    final seen = _day(newest?['date']);
    if (part.isEmpty || seen == null) continue;
    final days = day.difference(seen).inDays;
    if (days > diaryGoingDays) continue;
    final id = work['id'] as String;
    last[id] = newest!;
    going.add(DiaryGoing(id, part));
  }
  return going
    ..sort((a, b) => diaryEntryIsNewer(last[a.id]!, last[b.id]!) ? -1 : 1);
}
