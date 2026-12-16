import 'dart:math';

import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';

// NDL Search sorts results by the reading of the title, not by how well
// they match, so the app ranks them itself. The weights were chosen on
// about 25 measured searches (titles, volumes, kana, typos, title and
// author together); the tests check the order they give, not the numbers.

/// How a result matched the search
enum NDLMatchKind { title, creator, none }

/// A search result with how well it matches the query
class NDLScoredResult {
  NDLScoredResult(this.result, this.score, this.base, this.kind, this.index);

  final NDLSearchResult result;

  /// [base] with the volume, ISBN and edition taken into account
  final double score;

  /// How well the title or the author matches
  final double base;

  final NDLMatchKind kind;

  // the position in NDL Search's results, the last tie-breaker
  final int index;

  bool get isAccessibilityEdition => _isAccessibilityEdition(result);
}

// large print, braille and audio editions, made for readers who need them
final _accessibility = RegExp(r'大活字|点字|録音|DAISY|デイジー|朗読|オーディオブック|拡大写本');
final _special = RegExp(r'特装|限定|特別|付き|同梱');

bool _isAccessibilityEdition(NDLSearchResult result) => [
      result.edition,
      result.series,
      result.volume,
    ].whereType<String>().any(_accessibility.hasMatch);

/// "Vol. 13", "巻1", "第1巻", "(1)", "[2]" to 13, 1, 1, 1, 2; 上中下 to
/// 1, 2, 3. [pure] is false when the volume has more, e.g. "短編集1".
class _Volume {
  const _Volume(this.number, {required this.pure});

  final int? number;
  final bool pure;

  static _Volume of(String? volume) {
    if (volume == null) return const _Volume(null, pure: false);
    final text = foldWidth(volume).trim();
    // 上, 上巻, 前編
    const labels = {'上': 1, '中': 2, '下': 3, '前': 1, '後': 2};
    final label = RegExp(r'^(上|中|下)巻?$|^(前|後)編$').firstMatch(text);
    if (label != null) {
      return _Volume(labels[label.group(1) ?? label.group(2)], pure: true);
    }

    final pure = RegExp(
      r'^(?:vol\.?|巻|第)?\s*[(\[]?(\d+)[)\]]?\s*巻?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (pure != null) return _Volume(int.parse(pure.group(1)!), pure: true);

    final any = RegExp(r'\d+').firstMatch(text);
    return _Volume(any != null ? int.parse(any.group(0)!) : null, pure: false);
  }
}

/// How well [result] matches the title text [query], 0 for not at all
double _titleScore(NDLSearchResult result, String query) {
  final asked = foldTitle(query);
  if (asked.isEmpty) return 0;
  final askedReading = foldReading(query);
  final title = foldTitle(result.title);
  final reading = foldReading(result.titleReading ?? '');
  if (title.isEmpty) return 0;

  final askedLength = asked.runes.length;
  final titleLength = title.runes.length;
  final words = query.split(' ').where((e) => e.isNotEmpty).toList();

  if (title == asked) return 100;
  // kana typed for a title in kanji
  if (reading.isNotEmpty && reading == askedReading) return 95;
  if (title.startsWith(asked)) {
    return 75.0 - min(15, titleLength - askedLength);
  }
  if (reading.isNotEmpty &&
      askedReading.runes.length >= 3 &&
      reading.startsWith(askedReading)) {
    return 70;
  }
  if (words.length > 1 && words.every((w) => title.contains(foldTitle(w)))) {
    return 50 + 25 * min(1, askedLength / titleLength);
  }
  if (title.contains(asked)) {
    return 40 + 20 * askedLength / titleLength;
  }
  // typos and other okurigana, e.g. 取りに行く for 取りにいく
  // Even a perfect match of the shorter string cannot reach 60% if
  // lengths differ too much. Skip the edit-distance matrix in that case.
  double candidate(String a, String b, int x, int y) =>
      min(x, y) * 5 < max(x, y) * 3 ? 0 : similarity(a, b);
  final similar = max(
    candidate(title, asked, titleLength, askedLength),
    candidate(
        reading, askedReading, reading.runes.length, askedReading.runes.length),
  );
  return similar >= 0.6 ? 60 * similar : 0;
}

bool _hasCreator(NDLSearchResult result, String words) {
  final name = foldTitle(words);
  final reading = foldReading(words);
  if (name.isEmpty) return false;
  return result.creatorKeys.any((c) => foldTitle(c).contains(name)) ||
      result.creatorReadings.any((c) => foldReading(c).contains(reading));
}

bool _isCreator(String creator, String? creatorReading, String query) =>
    foldTitle(creator) == foldTitle(query) ||
    (creatorReading != null &&
        foldReading(creatorReading) == foldReading(query));

/// Scores one result of a search for [query]
NDLScoredResult scoreNDLResult(
  NDLSearchResult result,
  SearchQuery query, {
  int index = 0,
}) {
  final tokens = query.tokens;

  // the title alone, or some words as the title and the others as the
  // author, in either order ("こころ 夏目漱石", "夏目漱石 こころ")
  final splits = <List<String>>[
    [query.core, ''],
    for (var i = 1; i < tokens.length; i++) ...[
      [tokens.sublist(0, i).join(' '), tokens.sublist(i).join(' ')],
      [tokens.sublist(i).join(' '), tokens.sublist(0, i).join(' ')],
    ],
  ];

  var base = 0.0;
  var kind = NDLMatchKind.none;
  String? title;
  for (final split in splits) {
    final creator = split[1];
    if (creator.isNotEmpty && !_hasCreator(result, creator)) continue;
    var score = _titleScore(result, split[0]);
    if (score <= 0) continue;
    if (creator.isNotEmpty) score += 25;
    if (score > base) {
      base = score;
      kind = NDLMatchKind.title;
      title = split[0];
    }
  }

  // a search for an author: the first creator scores above a translator
  final creators = result.creatorKeys;
  for (var i = 0; i < creators.length; i++) {
    final reading =
        i < result.creatorReadings.length ? result.creatorReadings[i] : null;
    if (_isCreator(creators[i], reading, query.core)) {
      final score = i == 0 ? 90.0 : 80.0;
      if (score > base) {
        base = score;
        kind = NDLMatchKind.creator;
        title = null;
      }
      break;
    }
  }

  // the exact title with a subtitle the user didn't type: a side story,
  // a guide, "the manga of"
  if (result.hasSubtitle &&
      title != null &&
      foldTitle(result.title) == foldTitle(title)) {
    base -= 5;
  }

  var score = base;
  if (query.hasVolume) {
    final asked =
        query.volume ?? const {'上': 1, '中': 2, '下': 3}[query.volumeLabel];
    final volume = _Volume.of(result.volume);
    if (volume.number == null) {
      score -= 5;
    } else if (volume.number == asked) {
      score += volume.pure ? 30 : 10;
    } else {
      score -= 25;
    }

    // or the number is part of the title, e.g. アポロ 13
    final whole = _titleScore(result, query.normalized);
    if (whole > score) {
      score = whole;
      base = max(base, whole);
      kind = NDLMatchKind.title;
    }
  }

  if (result.isbn == null) score -= 15;
  if (_isAccessibilityEdition(result) &&
      !_accessibility.hasMatch(query.normalized)) {
    score -= 40;
  }
  final edition = result.edition;
  if (edition != null && _special.hasMatch(edition)) score -= 8;

  return NDLScoredResult(result, score, base, kind, index);
}

/// [results] best first. Of results that score the same, books with more
/// editions in the results come first, as a sign that they're read more.
List<NDLScoredResult> rankNDLResults(
  List<NDLSearchResult> results,
  SearchQuery query, {
  Map<String, int> confirmations = const {},
}) {
  var scored = [
    for (var i = 0; i < results.length; i++)
      scoreNDLResult(results[i], query, index: i),
  ];

  // a search for an author: a book titled with the name but by someone
  // else is about the author ("宮部みゆき" by 鼎書房), after the author's own.
  // Only when such books are few next to the author's: a person in many
  // books' titles is a story read more than the person's own books
  // ("宮本武蔵" by 吉川英治, "さくら" by 西加奈子)
  bool byPerson(NDLSearchResult r) {
    for (var i = 0; i < r.creatorKeys.length; i++) {
      final reading =
          i < r.creatorReadings.length ? r.creatorReadings[i] : null;
      if (_isCreator(r.creatorKeys[i], reading, query.core)) return true;
    }
    return false;
  }

  bool aboutPerson(NDLScoredResult s) =>
      s.kind == NDLMatchKind.title &&
      s.base > 85 &&
      foldTitle(s.result.title) == foldTitle(query.core) &&
      !byPerson(s.result);

  final byAuthor = scored.where((s) => s.kind == NDLMatchKind.creator).length;
  final about = scored.where(aboutPerson).length;
  if (byAuthor >= 2 && about * 10 <= byAuthor) {
    scored = [
      for (final s in scored)
        aboutPerson(s)
            ? NDLScoredResult(
                s.result, s.score - (s.base - 85), 85, s.kind, s.index)
            : s,
    ];
  }

  // Folding titles and parsing volumes inside the comparator repeats
  // the same work for every tie, especially for broad searches.
  final works = <NDLScoredResult, String>{};
  final volumes = <NDLScoredResult, int?>{};
  final editions = <String, int>{};
  final newest = <String, int>{};
  String edition(NDLScoredResult s) => '${works[s]}/${volumes[s]}';
  for (final s in scored) {
    final r = s.result;
    final key = '${foldTitle(r.title)}/${foldTitle(r.creatorSurname ?? '')}';
    works[s] = key;
    volumes[s] = _Volume.of(r.volume).number;
    final id = edition(s);
    editions[id] = (editions[id] ?? 0) + 1;
    newest[key] = max(newest[key] ?? 0, r.publicationYear ?? 0);
  }

  double total(NDLScoredResult s) =>
      s.base > 0 ? s.score + min(8, 2 * (editions[edition(s)]! - 1)) : s.score;

  final totals = {for (final s in scored) s: total(s)};
  scored.sort((a, b) {
    var c = totals[b]!.compareTo(totals[a]!);
    if (c != 0) return c;
    // Agreement between catalogs only breaks ties, never a better match.
    if (confirmations.isNotEmpty) {
      c = (confirmations[b.result.isbn] ?? 0)
          .compareTo(confirmations[a.result.isbn] ?? 0);
      if (c != 0) return c;
    }
    c = (a.result.isbn == null ? 1 : 0)
        .compareTo(b.result.isbn == null ? 1 : 0);
    if (c != 0) return c;
    // of a novel and its manga with the same title, the novel is usually
    // the original (and a manga search finds only manga anyway)
    c = (a.result.isManga ? 1 : 0).compareTo(b.result.isManga ? 1 : 0);
    if (c != 0) return c;
    // the editions of a book together, the newest book first
    final workA = works[a]!;
    final workB = works[b]!;
    c = newest[workB]!.compareTo(newest[workA]!);
    if (c != 0) return c;
    c = workA.compareTo(workB);
    if (c != 0) return c;
    // volumes in order, 上 before 下
    c = (volumes[a] ?? 0).compareTo(volumes[b] ?? 0);
    if (c != 0) return c;
    c = (b.result.publicationYear ?? 0)
        .compareTo(a.result.publicationYear ?? 0);
    if (c != 0) return c;
    return a.index.compareTo(b.index);
  });
  return scored;
}

/// Whether the results have a book that's very likely the one searched
/// for, so there's no need to search more. When [query] asks for a
/// volume, the volume has to be there too.
bool hasStrongMatch(List<NDLScoredResult> ranked, SearchQuery query) =>
    ranked.any((s) =>
        s.base >= 70 &&
        s.kind != NDLMatchKind.creator &&
        !s.isAccessibilityEdition &&
        (!query.hasVolume || s.score >= s.base));
