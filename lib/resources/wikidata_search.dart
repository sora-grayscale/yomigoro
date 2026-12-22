import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:http/http.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/diary/diary_wikidata.dart';

/// A work found on Wikidata: the fields of a new work, and the names of
/// the item, to tell whether the work is in the diary already
class WikidataWork extends DiaryFoundWork {
  const WikidataWork(super.work, super.names);

  String get id => (work['external_ids'] as Map)['wikidata'] as String;
}

/// Looks up works on Wikidata by a title typed. Only the title is sent.
///
/// Three requests at once: the full text search of wikidata.org, limited
/// to items of the classes in [wikidataKinds]; the search there of names by
/// their start, as the full text search finds only whole words (インセプ
/// finds nothing); and the titles of Japanese Wikipedia, whose redirects
/// know what people call works (逃げ恥, or ブレイキングバッド without its
/// dot). Then one SPARQL query for what the diary takes of them, a few
/// kilobytes, where wbgetentities would send every claim, hundreds of
/// kilobytes for famous films. An article is often of the manga or novel
/// (葬送のフリーレン), so the query takes the works made from it too. The
/// rows come back in the shape of wbgetentities, which the rules in
/// diary_wikidata.dart (and core/diary in Go) read.
///
/// One search at a time: a new one aborts the one before. One of the three
/// failing or slow isn't waited for when another found something. After 429
/// or a server error nothing is asked for a while, as Wikimedia asks of
/// clients.
class WikidataSearch {
  WikidataSearch({Client? client, DateTime Function()? clock})
      : _client = client,
        _now = clock ?? DateTime.now;

  static const userAgent =
      'Yomigoro (https://github.com/sora-grayscale/yomigoro)';
  static const _timeout = Duration(seconds: 5);
  static const _found = 10;
  static const _longest = 100;
  // the most works listed
  static const _most = 5;
  // how long the others are waited for once one has found something
  static const _patience = Duration(milliseconds: 1500);

  final Client? _client;
  Client? _owned;
  final DateTime Function() _now;
  Completer<void>? _abort;
  DateTime? _pausedUntil;
  // what was found for a title, the latest last. Not by the title folded:
  // Wikimedia finds other things for ふりーれん than for フリーレン.
  final _cache = <String, _Found>{};

  /// Ends the search under way, if any
  void cancel() {
    final abort = _abort;
    if (abort != null && !abort.isCompleted) abort.complete();
    _abort = null;
  }

  void close() {
    cancel();
    _owned?.close();
    _owned = null;
  }

  /// How a title is told from another looked up
  static String keyOf(String typed) => typed.trim().toLowerCase();

  /// Works of the title [typed], the best first, as new works without an
  /// id, up to five. Empty when none is found or the title is too short;
  /// null when Wikidata couldn't be asked: no network, an error, a pause
  /// after one, or a newer search.
  Future<List<WikidataWork>?> search(String typed) async {
    if (diaryFold(typed).runes.length < 2) return const [];
    final key = keyOf(typed);
    var found = _cache.remove(key);
    if (found == null) {
      found = await _search(typed);
      if (found == null) return null;
    }
    // one that lacks what failed is asked for again
    if (found.whole) _cache[key] = found;
    if (_cache.length > 50) _cache.remove(_cache.keys.first);

    final works = <WikidataWork>[];
    for (final id in rankWikidata(typed, found.items, found.hints)) {
      if (works.length >= _most) break;
      final item = found.items.firstWhere((item) => item['id'] == id);
      final work = workFromWikidata(item, found.names, typed);
      if (work != null) works.add(WikidataWork(work, wikidataNames(item)));
    }
    return works;
  }

  Future<_Found?> _search(String typed) async {
    final until = _pausedUntil;
    if (until != null && _now().isBefore(until)) return null;
    cancel();
    final abort = _abort = Completer<void>();
    // only words, in lowercase: no search syntax such as -, ", intitle:,
    // AND or OR; and not a whole page pasted
    var words = typed.replaceAll(diaryNotWord, ' ').trim().toLowerCase();
    if (words.isEmpty) return const _Found([], {});
    if (words.length > _longest) words = words.substring(0, _longest);

    final pages = <DiaryWikiPage>[];
    final pageItems = <String?>[];
    final byWords = <String>[], byStart = <String>[];
    final answers = await _gather([
      _byWords(words, byWords, abort),
      _byStart(words, byStart, abort),
      _articles(words, pages, pageItems, abort),
    ], abort);
    if (abort.isCompleted || answers.every((answer) => answer != true)) {
      return null;
    }
    final whole = answers.every((answer) => answer == true);

    final hints = wikipediaHints(typed, pages).take(5).toList();
    final sources = [
      for (final i in hints)
        if (pageItems[i] != null) pageItems[i]!,
    ];
    final ids = {...sources, ...byWords, ...byStart}.toList();
    if (ids.isEmpty) return _Found(const [], const {}, whole: whole);

    final details = await _get(
      Uri.https('query.wikidata.org', '/sparql', {
        'query': sparqlFor(ids, madeFrom: sources),
        'format': 'json',
      }),
      abort,
    );
    if (details == null) return null;
    return _Found.fromSparql(ids, details,
        hints: [for (final i in hints) pages[i].title], whole: whole);
  }

  /// The answers of [asked], whether each found something (true), nothing
  /// or failed (null); null too for those not done [_patience] after one
  /// found something
  Future<List<bool?>> _gather(
      List<Future<bool?>> asked, Completer<void> abort) async {
    final answers = List<bool?>.filled(asked.length, null);
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    Timer? patience;
    abort.future.then((_) => finish());
    var left = asked.length;
    for (var i = 0; i < asked.length; i++) {
      asked[i].then((found) {
        if (done.isCompleted) return;
        if (found != null) answers[i] = true;
        if (--left == 0) return finish();
        if (found == true) patience ??= Timer(_patience, finish);
      });
    }
    await done.future;
    patience?.cancel();
    return answers;
  }

  /// Items of the diary's kinds with every word, into [ids]
  Future<bool?> _byWords(
      String words, List<String> ids, Completer<void> abort) async {
    final kinds = [for (final kind in wikidataKinds.keys) 'P31=$kind'];
    // a word in hiragana in katakana too, as most titles have it
    final either = words.split(' ').map((word) {
      final katakana = diaryKatakana(word);
      return katakana == null ? word : '($word OR $katakana)';
    }).join(' ');
    final search = await _get(
      Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': '$either haswbstatement:${kinds.join('|')}',
        'srnamespace': '0',
        'srlimit': '$_found',
        'srprop': '',
        'format': 'json',
        'formatversion': '2',
        // no maxlag: it is for bots, and counts the lag of the query
        // service, often minutes, which a search typed by hand isn't
        // held back by
      }),
      abort,
    );
    if (search == null) return null;
    final query = search['query'];
    final hits = query is Map ? query['search'] : null;
    for (final hit in hits is List ? hits : const []) {
      final title = hit is Map ? hit['title'] : null;
      if (title is String && _itemId.hasMatch(title)) ids.add(title);
    }
    return ids.isNotEmpty;
  }

  /// Items with a name starting with [words], into [ids]
  Future<bool?> _byStart(
      String words, List<String> ids, Completer<void> abort) async {
    final names = await _get(
      Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbsearchentities',
        'search': words,
        'language': 'ja',
        'uselang': 'ja',
        'type': 'item',
        'limit': '$_found',
        'format': 'json',
      }),
      abort,
    );
    if (names == null) return null;
    final hits = names['search'];
    for (final hit in hits is List ? hits : const []) {
      final id = hit is Map ? hit['id'] : null;
      if (id is String && _itemId.hasMatch(id)) ids.add(id);
    }
    return ids.isNotEmpty;
  }

  /// Articles of Japanese Wikipedia whose titles, or redirects to them,
  /// start with [words], into [pages], and their items into [items]
  Future<bool?> _articles(String words, List<DiaryWikiPage> pages,
      List<String?> items, Completer<void> abort) async {
    final data = await _get(
      Uri.https('ja.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'prefixsearch',
        'gpssearch': [
          for (final word in words.split(' ')) diaryKatakana(word) ?? word,
        ].join(' '),
        'gpsnamespace': '0',
        'gpslimit': '$_found',
        'redirects': '1',
        'prop': 'pageprops',
        'ppprop': 'wikibase_item',
        'format': 'json',
        'formatversion': '2',
      }),
      abort,
    );
    if (data == null) return null;
    final query = data['query'];
    List<Map> maps(Object? list) =>
        [if (list is List) ...list.whereType<Map>()];
    final from = <Object?, List<String>>{};
    for (final redirect in maps(query is Map ? query['redirects'] : null)) {
      final name = redirect['from'];
      if (name is String) (from[redirect['to']] ??= []).add(name);
    }
    int index(Map page) => page['index'] is int ? page['index'] as int : 999;
    final found = maps(query is Map ? query['pages'] : null)
      ..sort((a, b) => index(a).compareTo(index(b)));
    for (final page in found) {
      final title = page['title'];
      if (title is! String) continue;
      final props = page['pageprops'];
      final item = props is Map ? props['wikibase_item'] : null;
      pages.add(DiaryWikiPage(title, from[title] ?? const []));
      items.add(item is String && _itemId.hasMatch(item) ? item : null);
    }
    return pages.isNotEmpty;
  }

  static final _itemId = RegExp(r'^Q\d+$');

  Future<Map<String, Object?>?> _get(Uri uri, Completer<void> abort) async {
    if (abort.isCompleted) return null;
    final client = _client ?? (_owned ??= Client());
    // its own end, so that one timing out leaves the others
    final end = Completer<void>();
    void stop() {
      if (!end.isCompleted) end.complete();
    }

    abort.future.then((_) => stop());
    try {
      final request = AbortableRequest('GET', uri, abortTrigger: end.future)
        ..headers['User-Agent'] = userAgent
        ..headers['Accept'] = 'application/json';
      final response = await client
          .send(request)
          .then(Response.fromStream)
          .timeout(_timeout, onTimeout: () {
        stop();
        throw TimeoutException('Wikidata timed out');
      });
      if (abort.isCompleted) return null;
      if (response.statusCode == 429 || response.statusCode >= 500) {
        _pause(response.headers['retry-after']);
        return null;
      }
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) return null;
      if (data['error'] != null) return null;
      return data.cast<String, Object?>();
    } catch (_) {
      return null;
    }
  }

  /// Nothing is asked for as long as Retry-After says, in seconds or as a
  /// date, from ten seconds to ten minutes
  void _pause(String? retryAfter) {
    final now = _now();
    final text = retryAfter?.trim() ?? '';
    var wait = Duration(seconds: int.tryParse(text) ?? 0);
    if (int.tryParse(text) == null && text.isNotEmpty) {
      try {
        wait = HttpDate.parse(text).difference(now.toUtc());
      } catch (_) {
        // HttpDate.parse throws HttpException: as if not said
      }
    }
    const least = Duration(seconds: 10), most = Duration(minutes: 10);
    if (wait < least) wait = least;
    if (wait > most) wait = most;
    _pausedUntil = now.add(wait);
  }

  /// The SPARQL query for what the diary takes of items [ids]: the claims
  /// read with their ranks (and the precision of dates), labels and
  /// aliases in [wikidataLanguages], the number of sitelinks, and the
  /// names of directors who aren't deprecated; and the same of the works of
  /// the diary's kinds based on, derived from or part of [madeFrom]
  static String sparqlFor(List<String> ids,
      {List<String> madeFrom = const []}) {
    String all(Iterable<String> ids) => ids.map((id) => 'wd:$id').join(' ');
    // asked for first by name (WITH, of Blazegraph), as inside the query
    // it takes minutes
    final made = madeFrom.isEmpty
        ? ''
        : '''
WITH { SELECT DISTINCT ?item WHERE {
  { VALUES ?item { ${all(ids)} } } UNION {
    VALUES ?source { ${all(madeFrom)} }
    ?item (wdt:P144|^wdt:P4969|^wdt:P527) ?source ; wdt:P31 ?class .
    VALUES ?class { ${all(wikidataKinds.keys)} }
  }
} LIMIT 60 } AS %items
''';
    final items =
        madeFrom.isEmpty ? 'VALUES ?item { ${all(ids)} }' : 'INCLUDE %items';
    final properties = [
      'P31', 'P577', 'P580', 'P57', 'P1476', 'P1814', //
      for (final pair in wikidataIds) pair[0],
    ];
    final languages = wikidataLanguages.map((lang) => '"$lang"').join(', ');
    return '''
SELECT ?item ?field ?value ?precision ?rank ?of
${made}WHERE {
  $items
  {
    VALUES ?field { ${properties.map((p) => 'wd:$p').join(' ')} }
    ?field wikibase:claim ?claim ; wikibase:statementProperty ?ps .
    ?item ?claim ?statement . ?statement ?ps ?value ; wikibase:rank ?rank .
    OPTIONAL {
      ?field wikibase:statementValue ?psv .
      ?statement ?psv ?time . ?time wikibase:timePrecision ?precision .
    }
  } UNION {
    ?item rdfs:label ?value . FILTER(LANG(?value) IN ($languages))
    BIND("label" AS ?field)
  } UNION {
    ?item skos:altLabel ?value . FILTER(LANG(?value) IN ($languages))
    BIND("alias" AS ?field)
  } UNION {
    ?item wikibase:sitelinks ?value . BIND("sitelinks" AS ?field)
  } UNION {
    ?item p:P57 ?director . ?director ps:P57 ?of ; wikibase:rank ?rank .
    FILTER(?rank != wikibase:DeprecatedRank)
    ?of rdfs:label ?value . FILTER(LANG(?value) IN ($languages))
    BIND("name" AS ?field)
  }
}''';
  }
}

class _Found {
  const _Found(this.items, this.names,
      {this.hints = const [], this.whole = true});

  final List<DiaryRow> items;
  final Map<String, Object?> names;
  // the titles of the articles about what was typed
  final List<String> hints;
  // whether all that was asked answered
  final bool whole;

  static const _entity = 'http://www.wikidata.org/entity/';
  static const _ranks = {
    'http://wikiba.se/ontology#PreferredRank': 'preferred',
    'http://wikiba.se/ontology#NormalRank': 'normal',
    'http://wikiba.se/ontology#DeprecatedRank': 'deprecated',
  };

  static String? _id(Object? uri) => uri is String && uri.startsWith(_entity)
      ? uri.substring(_entity.length)
      : null;

  /// The rows of a SPARQL result as wbgetentities gives items, in the
  /// order of [ids], then those made from them, by number. SPARQL keeps no order of statements, so values are
  /// sorted to keep a search giving the same work each time.
  factory _Found.fromSparql(List<String> ids, Map<String, Object?> data,
      {List<String> hints = const [], bool whole = true}) {
    final results = data['results'];
    final bindings = results is Map ? results['bindings'] : null;
    final rows = <Map<String, Map<String, Object?>>>[
      for (final row in bindings is List ? bindings : const [])
        if (row is Map)
          {
            for (final entry in row.entries)
              if (entry.value is Map)
                entry.key as String:
                    (entry.value as Map).cast<String, Object?>(),
          },
    ]..sort((a, b) => _compare(a['value']?['value'], b['value']?['value']));

    final made = {
      for (final row in rows)
        if (_id(row['item']?['value']) != null) row['item']!['value'] as String,
    }.toList()
      ..sort(_compare);
    final items = {
      for (final id in {...ids, for (final uri in made) _id(uri)!})
        id: <String, Object?>{
          'id': id,
          'labels': <String, Object?>{},
          'aliases': <String, Object?>{},
          'claims': <String, Object?>{},
          'sitelinks': 0,
        },
    };
    final names = <String, Object?>{};
    for (final row in rows) {
      final item = items[_id(row['item']?['value'])];
      final field = row['value'];
      final text = field?['value'];
      if (item == null || text is! String) continue;
      final lang = field!['xml:lang'];
      Map<String, Object?> label() => {'language': lang, 'value': text};
      switch (row['field']?['value']) {
        case 'label':
          if (lang is String) (item['labels'] as Map)[lang] = label();
          break;
        case 'alias':
          if (lang is String) {
            ((item['aliases'] as Map)[lang] ??= <Object?>[]).add(label());
          }
          break;
        case 'sitelinks':
          item['sitelinks'] = int.tryParse(text) ?? 0;
          break;
        case 'name':
          final of = _id(row['of']?['value']);
          if (of != null && lang is String) {
            ((names[of] ??= <String, Object?>{}) as Map)[lang] = label();
          }
          break;
        default:
          final property = _id(row['field']?['value']);
          if (property == null) continue;
          final value = _value(property, text, row);
          if (value == null) continue;
          ((item['claims'] as Map)[property] ??= <Object?>[]).add({
            'mainsnak': {
              'datavalue': {'value': value},
            },
            'rank': _ranks[row['rank']?['value']] ?? 'normal',
          });
      }
    }
    return _Found(items.values.toList(), names, hints: hints, whole: whole);
  }

  /// Items by their number (Q9 before Q10), other values as text
  static int _compare(Object? a, Object? b) {
    final x = int.tryParse(_id(a)?.substring(1) ?? '');
    final y = int.tryParse(_id(b)?.substring(1) ?? '');
    if (x != null && y != null) return x.compareTo(y);
    return '$a'.compareTo('$b');
  }

  /// A value of a statement as wbgetentities gives it; null for no value
  /// or an unknown one, which SPARQL gives as a blank node or a made up IRI
  static Object? _value(
      String property, String text, Map<String, Map<String, Object?>> row) {
    final type = row['value']?['type'];
    final item = _id(text);
    if (item != null) return {'id': item};
    if (type != 'literal' && type != 'typed-literal') return null;
    if (property == 'P577' || property == 'P580') {
      final precision = int.tryParse('${row['precision']?['value']}');
      if (precision == null) return null;
      return {
        'time': text.startsWith('-') ? text : '+$text',
        'precision': precision,
      };
    }
    final lang = row['value']?['xml:lang'];
    if (lang is String) return {'text': text, 'language': lang};
    return text;
  }
}
