import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:http/http.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/diary/diary_wikidata.dart';

/// A work found on Wikidata: the fields of a new work, and the names of
/// the item, to tell whether the work is in the diary already
class WikidataWork {
  const WikidataWork(this.work, this.names);

  final DiaryRow work;
  final List<String> names;

  String get id => (work['external_ids'] as Map)['wikidata'] as String;
}

/// Looks up works on Wikidata by a title typed. Only the title is sent.
///
/// Two or three requests: the full text search of wikidata.org, limited to
/// items of the classes in [wikidataKinds], for up to ten items; when that
/// finds less than three, the search of names by their start too, as the
/// full text search finds only whole words (インセプ finds nothing, where
/// インセプション is found by its start); then one SPARQL
/// query for what the diary takes of them, a few kilobytes, where
/// wbgetentities would send every claim, hundreds of kilobytes for famous
/// films. The rows come back in the shape of wbgetentities, which the
/// rules in diary_wikidata.dart (and core/diary in Go) read.
///
/// One search at a time: a new one aborts the one before. After 429 or a
/// server error nothing is asked for a while, as Wikimedia asks of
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

  final Client? _client;
  Client? _owned;
  final DateTime Function() _now;
  Completer<void>? _abort;
  DateTime? _pausedUntil;
  // items and names found for a folded title, the latest last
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

  /// Works of the title [typed], the best first, as new works without an
  /// id: up to three, or five when the fourth and fifth have a name that is
  /// the title typed. Empty when none is found or the title is too short;
  /// null when Wikidata couldn't be asked: no network, an error, a pause
  /// after one, or a newer search.
  Future<List<WikidataWork>?> search(String typed) async {
    final key = diaryFold(typed);
    if (key.runes.length < 2) return const [];
    var found = _cache.remove(key);
    if (found == null) {
      found = await _search(typed);
      if (found == null) return null;
    }
    _cache[key] = found;
    if (_cache.length > 50) _cache.remove(_cache.keys.first);

    final works = <WikidataWork>[];
    for (final id in rankWikidata(typed, found.items)) {
      final item = found.items.firstWhere((item) => item['id'] == id);
      final work = workFromWikidata(item, found.names, typed);
      if (work == null) continue;
      final names = wikidataNames(item);
      final exact = names.any((name) => diaryFold(name) == key);
      if (works.length >= 3 && !exact || works.length >= 5) break;
      works.add(WikidataWork(work, names));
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
    var words = typed.replaceAll(_notWord, ' ').trim().toLowerCase();
    if (words.isEmpty) return const _Found([], {});
    if (words.length > _longest) words = words.substring(0, _longest);
    final kinds = [for (final kind in wikidataKinds.keys) 'P31=$kind'];
    final search = await _get(
      Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': '$words haswbstatement:${kinds.join('|')}',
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
    final ids = <String>[];
    final query = search['query'];
    final hits = query is Map ? query['search'] : null;
    for (final hit in hits is List ? hits : const []) {
      final title = hit is Map ? hit['title'] : null;
      if (title is String && _itemId.hasMatch(title)) ids.add(title);
    }
    if (ids.length < 3) {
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
        if (id is String && _itemId.hasMatch(id) && !ids.contains(id)) {
          ids.add(id);
        }
      }
    }
    if (ids.isEmpty) return const _Found([], {});

    final details = await _get(
      Uri.https('query.wikidata.org', '/sparql', {
        'query': sparqlFor(ids),
        'format': 'json',
      }),
      abort,
    );
    if (details == null) return null;
    return _Found.fromSparql(ids, details);
  }

  static final _notWord = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);
  static final _itemId = RegExp(r'^Q\d+$');

  Future<Map<String, Object?>?> _get(Uri uri, Completer<void> abort) async {
    if (abort.isCompleted) return null;
    final client = _client ?? (_owned ??= Client());
    try {
      final request = AbortableRequest('GET', uri, abortTrigger: abort.future)
        ..headers['User-Agent'] = userAgent
        ..headers['Accept'] = 'application/json';
      final response = await client
          .send(request)
          .then(Response.fromStream)
          .timeout(_timeout, onTimeout: () {
        if (!abort.isCompleted) abort.complete();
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
  /// names of directors who aren't deprecated
  static String sparqlFor(List<String> ids) {
    final properties = [
      'P31', 'P577', 'P580', 'P57', 'P1476', 'P1814', //
      for (final pair in wikidataIds) pair[0],
    ];
    final languages = wikidataLanguages.map((lang) => '"$lang"').join(', ');
    return '''
SELECT ?item ?field ?value ?precision ?rank ?of WHERE {
  VALUES ?item { ${ids.map((id) => 'wd:$id').join(' ')} }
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
  const _Found(this.items, this.names);

  final List<DiaryRow> items;
  final Map<String, Object?> names;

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
  /// order of [ids]. SPARQL keeps no order of statements, so values are
  /// sorted to keep a search giving the same work each time.
  factory _Found.fromSparql(List<String> ids, Map<String, Object?> data) {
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

    final items = {
      for (final id in ids)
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
    return _Found(items.values.toList(), names);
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
