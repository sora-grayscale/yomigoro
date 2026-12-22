/// Works found on Wikidata: which items are works the diary records, how
/// they rank for a title typed, and how an item becomes a work. The same
/// rules are in Go (core/diary/wikidata.go), both run the cases in
/// core/testdata/wikidata.json. The requests are in
/// lib/resources/wikidata_search.dart.
library diary_wikidata;

import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';

/// The classes (P31) of the items looked for, with the kind of work each
/// is. Items of other classes, such as novels, songs or people, are not
/// works of the diary. Subclasses aren't followed, so each is listed.
/// Animation isn't always in the class: an anime may be only a television
/// series, which [wikidataKind] looks into further.
const wikidataKinds = {
  'Q11424': diaryMovie, // film
  'Q24862': diaryMovie, // short film
  'Q202866': diaryMovie, // animated film
  'Q20650540': diaryMovie, // anime film
  'Q93204': diaryMovie, // documentary film
  'Q506240': diaryMovie, // television film
  'Q229390': diaryMovie, // 3D film
  'Q5398426': diaryDrama, // television series
  'Q1259759': diaryDrama, // miniseries
  'Q526877': diaryDrama, // web series
  'Q3464665': diaryDrama, // television series season
  'Q63952888': diaryAnime, // anime television series
  'Q1107': diaryAnime, // anime
  'Q100269041': diaryAnime, // anime television series season
  'Q220898': diaryAnime, // original video animation
  'Q1047299': diaryAnime, // original net animation
  'Q581714': diaryAnime, // animated series
  'Q117467246': diaryAnime, // animated television series
};

// which kind wins when an item is of classes of more than one
const _kindOrder = [diaryMovie, diaryAnime, diaryDrama];

/// The keys of external_ids for properties of an item
const wikidataIds = [
  ['P345', 'imdb'],
  ['P4947', 'tmdb_movie'],
  ['P4983', 'tmdb_tv'],
  ['P7222', 'eigacom'],
  ['P2465', 'allcinema'],
  ['P2508', 'kinenote'],
  ['P2509', 'moviewalker'],
  ['P6127', 'letterboxd'],
  ['P1874', 'netflix'],
  ['P8055', 'prime_video'],
  ['P9586', 'apple_tv'],
  ['P4086', 'mal'],
  ['P8600', 'tvmaze'],
];

/// The languages of labels read, in order: Japanese, English, and 'mul',
/// the label for all languages that Wikidata moves names written alike in
/// every language to
const wikidataLanguages = ['ja', 'en', 'mul'];

// most directors put in creators
const _creators = 3;

String _label(Object? labels, String lang) {
  if (labels is! Map) return '';
  final label = labels[lang];
  if (label is! Map) return '';
  final value = label['value'];
  return value is String ? value : '';
}

List<String> _aliases(DiaryRow item, String lang) {
  final all = item['aliases'];
  if (all is! Map) return const [];
  final list = all[lang];
  if (list is! List) return const [];
  return [
    for (final alias in list)
      if (alias is Map && alias['value'] is String) alias['value'] as String,
  ];
}

/// Values of a property, the preferred first, deprecated ones left out
List<Object?> _values(DiaryRow item, String property) {
  final claims = item['claims'];
  if (claims is! Map) return const [];
  final list = claims[property];
  if (list is! List) return const [];
  final preferred = <Object?>[];
  final normal = <Object?>[];
  for (final claim in list) {
    if (claim is! Map) continue;
    final snak = claim['mainsnak'];
    if (snak is! Map) continue;
    final data = snak['datavalue'];
    if (data is! Map || !data.containsKey('value')) continue;
    switch (claim['rank']) {
      case 'deprecated':
        break;
      case 'preferred':
        preferred.add(data['value']);
        break;
      default:
        normal.add(data['value']);
    }
  }
  return [...preferred, ...normal];
}

String _entityId(Object? value) {
  if (value is! Map) return '';
  final id = value['id'];
  return id is String ? id : '';
}

/// The kind of work an item is, '' if it isn't one: a film, else an anime,
/// else a drama, by all its classes, whatever their order. A drama with a
/// MyAnimeList ID (P4086) is an anime, as many anime are only television
/// series on Wikidata.
String wikidataKind(DiaryRow item) {
  final found = {
    for (final value in _values(item, 'P31')) wikidataKinds[_entityId(value)]
  };
  for (final kind in _kindOrder) {
    if (!found.contains(kind)) continue;
    if (kind == diaryDrama && _values(item, 'P4086').isNotEmpty) {
      return diaryAnime;
    }
    return kind;
  }
  return '';
}

final _yearPattern = RegExp(r'^\+(\d+)-');

/// The first year it came out anywhere, 0 if unknown: by the publication
/// dates (P577), else, as most series have only that, the start (P580).
/// Dates less precise than a year are left out.
int wikidataYear(DiaryRow item) {
  final year = _earliestYear(item, 'P577');
  return year > 0 ? year : _earliestYear(item, 'P580');
}

int _earliestYear(DiaryRow item, String property) {
  var year = 0;
  for (final value in _values(item, property)) {
    if (value is! Map) continue;
    final time = value['time'];
    final precision = value['precision'];
    if (time is! String || precision is! int || precision < 9) continue;
    final match = _yearPattern.firstMatch(time);
    if (match == null) continue;
    final y = int.tryParse(match.group(1)!);
    if (y == null || y < 1 || y > 9999) continue;
    if (year == 0 || y < year) year = y;
  }
  return year;
}

/// The Wikipedia articles and other pages about an item. A count stands
/// for them too, to keep test cases short.
int _sitelinks(DiaryRow item) {
  final links = item['sitelinks'];
  if (links is int) return links;
  return links is Map ? links.length : 0;
}

bool _isKanaRune(int c) =>
    (c >= 0x3041 && c <= 0x3096) ||
    (c >= 0x30A1 && c <= 0x30FA) ||
    (c >= 0xFF66 && c <= 0xFF9D);

/// If text has any hiragana or katakana but ー
bool _hasKana(String text) => text.runes.any(_isKanaRune);

/// If text is written only in kana, with ー, ・ and spaces
bool _isKana(String text) {
  if (diaryFold(text).isEmpty) return false;
  return text.runes.every((c) =>
      _isKanaRune(c) ||
      c == 0xFF9E ||
      c == 0xFF9F ||
      c == 0x30FC ||
      c == 0x30FB ||
      c == 0x20 ||
      c == 0x3000);
}

/// The fields of a work from an item: the Japanese label as the title, or
/// if there's none another name (see [_otherTitle]); the title in its own language as the
/// original title, if that isn't the title; the year it first came out;
/// up to three directors, by [names] (Q-id to labels in ja and en, as
/// wbgetentities gives them); a reading only when the item has one, or
/// when the title is written without kana and the title typed is a name
/// of it in kana (the kana in a title would make most such names short
/// ones, not readings); and the IDs of other sites. Null for an item that
/// isn't a work of the diary.
DiaryRow? workFromWikidata(
    DiaryRow item, Map<String, Object?> names, String typed) {
  final kind = wikidataKind(item);
  if (kind.isEmpty) return null;
  final work = <String, Object?>{'kind': kind};
  var title = _label(item['labels'], 'ja');
  final japanese = !diaryBlank(title);
  if (!japanese) title = _otherTitle(item, typed);
  work['title'] = title;

  // The original title is a title of the work (P1476) unless one of them
  // is the title already, as for most Japanese films. An English label
  // isn't taken for it, as it is often only the English title, unless the
  // item has no Japanese label to take the title from.
  final titles = <String>[
    for (final value in _values(item, 'P1476'))
      if (value is Map && value['text'] is String && !diaryBlank(value['text']))
        value['text'] as String,
  ];
  if (titles.isEmpty && !japanese) {
    titles
        .addAll([_label(item['labels'], 'en'), _label(item['labels'], 'mul')]);
  }
  var original = '';
  for (final text in titles) {
    if (diaryFold(text) == diaryFold(title)) {
      original = '';
      break;
    }
    if (original.isEmpty && !diaryBlank(text)) original = text;
  }
  if (original.isNotEmpty) work['original_title'] = original;

  final readings = _values(item, 'P1814');
  if (readings.isNotEmpty) {
    final reading = readings.first;
    if (reading is String && !diaryBlank(reading)) {
      work['title_reading'] = reading;
    }
  } else if (_isKana(typed) && !_hasKana(title)) {
    final folded = diaryFold(typed);
    if (_aliases(item, 'ja').any((name) => diaryFold(name) == folded)) {
      work['title_reading'] = typed.trim();
    }
  }

  final year = wikidataYear(item);
  if (year > 0) work['year'] = year;

  final creators = <String>[];
  for (final value in _values(item, 'P57')) {
    final labels = names[_entityId(value)];
    var name = '';
    for (final lang in wikidataLanguages) {
      name = _label(labels, lang);
      if (!diaryBlank(name)) break;
    }
    if (!diaryBlank(name) && creators.length < _creators) creators.add(name);
  }
  if (creators.isNotEmpty) work['creators'] = creators.join('、');

  final ids = <String, Object?>{};
  final id = item['id'];
  if (id is String && id.isNotEmpty) ids['wikidata'] = id;
  for (final pair in wikidataIds) {
    final values = _values(item, pair[0]);
    if (values.isEmpty) continue;
    final value = values.first;
    if (value is String && value.isNotEmpty) ids[pair[1]] = value;
  }
  work['external_ids'] = ids;
  return work;
}

/// The names of an item a work in the diary may have as its title,
/// reading or original title: the labels and aliases in Japanese, then in
/// English, then those for all languages (mul), each once
List<String> wikidataNames(DiaryRow item) {
  final names = <String>[];
  for (final lang in wikidataLanguages) {
    for (final name in [
      _label(item['labels'], lang),
      ..._aliases(item, lang)
    ]) {
      if (!diaryBlank(name) && !names.contains(name)) names.add(name);
    }
  }
  return names;
}

/// The title of an item without a Japanese label: its name that is the
/// title typed, as it is written there; else its English label, or the one
/// for all languages; else the title typed. A title only begun isn't taken
/// for the title.
String _otherTitle(DiaryRow item, String typed) {
  final query = diaryFold(typed);
  for (final name in wikidataNames(item)) {
    if (query.isNotEmpty && diaryFold(name) == query) return name;
  }
  for (final lang in const ['en', 'mul']) {
    final name = _label(item['labels'], lang);
    if (!diaryBlank(name)) return name;
  }
  return typed.trim();
}

class _Ranked {
  _Ranked(this.id, this.tier, this.links, this.year, this.order, this.season,
      this.title);

  final String id;
  int tier;
  final int links, year, order;
  final bool season;
  final String title;
}

/// An article found on Japanese Wikipedia for a title typed: its title,
/// and the redirects to it that were found
class DiaryWikiPage {
  const DiaryWikiPage(this.title, [this.from = const []]);

  final String title;
  final List<String> from;
}

/// What parts words, for searches and for [wikipediaHints]
final diaryNotWord = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);
final _disambiguator = RegExp(r'\s*[(（][^()（）]*[)）]\s*$');

List<String> _foldedWords(String typed) => [
      for (final word in typed.split(diaryNotWord))
        if (diaryFold(word).isNotEmpty) diaryFold(word),
    ];

/// If a folded name has every one of [words], and there are any
bool _holdsAll(String folded, List<String> words) =>
    words.isNotEmpty && words.every(folded.contains);

/// If an item is only a season of a series
bool _isSeason(DiaryRow item) {
  const seasons = {'Q3464665', 'Q100269041'};
  final classes = {
    for (final value in _values(item, 'P31'))
      if (wikidataKinds.containsKey(_entityId(value))) _entityId(value),
  };
  return classes.isNotEmpty && classes.every(seasons.contains);
}

/// The indexes of the pages that may be about the work typed: whose title,
/// or a redirect to it, has every word typed. The rest only mention it, or
/// are what the search fell back to.
List<int> wikipediaHints(String typed, List<DiaryWikiPage> pages) {
  final words = _foldedWords(typed);
  return [
    for (var i = 0; i < pages.length; i++)
      if ([pages[i].title, ...pages[i].from]
          .any((name) => _holdsAll(diaryFold(name), words)))
        i,
  ];
}

/// The items found for a title typed, by Q-id, leaving out those that
/// aren't works. First those with a name (label or alias) that is the
/// title typed; then those with one that is a title of [hints], the
/// articles of Wikipedia about what was typed (see [wikipediaHints]), in
/// their order and without what is in brackets at the end, as in "国宝
/// (映画)"; then those with one starting with the title typed; then those
/// with one that has every word typed. The rest, which the search found by
/// something else, only when there are no others. Within each, seasons of a
/// series last, then the more Wikipedia articles first, then the newer,
/// then as they came. A season named only as another item is left out, as
/// nothing would tell them apart.
List<String> rankWikidata(String typed, List<DiaryRow> items,
    [List<String> hints = const []]) {
  final query = diaryFold(typed);
  final hinted = <String, int>{};
  for (final hint in hints) {
    final folded = diaryFold(hint.replaceFirst(_disambiguator, ''));
    if (folded.isNotEmpty) hinted.putIfAbsent(folded, () => hinted.length);
  }
  final begun = hinted.length, holds = begun + 1, rest = begun + 2;
  final words = _foldedWords(typed);
  final list = <_Ranked>[];
  final seen = <String>{};
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final id = item['id'];
    if (id is! String || id.isEmpty || seen.contains(id)) continue;
    if (wikidataKind(item).isEmpty) continue;
    seen.add(id);
    var tier = rest;
    for (final lang in wikidataLanguages) {
      for (final name in [
        _label(item['labels'], lang),
        ..._aliases(item, lang)
      ]) {
        final folded = diaryFold(name);
        if (folded.isEmpty) continue;
        final at = folded == query
            ? -1
            : hinted[folded] ??
                (folded.startsWith(query)
                    ? begun
                    : _holdsAll(folded, words)
                        ? holds
                        : rest);
        if (at < tier) tier = at;
      }
    }
    list.add(_Ranked(id, tier, _sitelinks(item), wikidataYear(item), i,
        _isSeason(item), diaryFold(_label(item['labels'], 'ja'))));
  }
  // a season named only as its series is left out below, and what it
  // matched counts for the series
  for (final season in list) {
    if (!season.season || season.title.isEmpty) continue;
    for (final series in list) {
      if (!series.season &&
          series.title == season.title &&
          season.tier < series.tier) {
        series.tier = season.tier;
      }
    }
  }
  list.sort((a, b) {
    if (a.tier != b.tier) return a.tier - b.tier;
    if (a.season != b.season) return a.season ? 1 : -1;
    if (a.links != b.links) return b.links - a.links;
    if (a.year != b.year) return b.year - a.year;
    return a.order - b.order;
  });
  final titles = {
    for (final ranked in list)
      if (!ranked.season && ranked.title.isNotEmpty) ranked.title,
  };
  return [
    for (final ranked in list)
      if (!(ranked.tier == rest && list.first.tier < rest) &&
          !(ranked.season && titles.contains(ranked.title)))
        ranked.id,
  ];
}
