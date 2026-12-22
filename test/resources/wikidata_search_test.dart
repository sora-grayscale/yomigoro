import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/resources/wikidata_search.dart';

// A real answer of query.wikidata.org to WikidataSearch.sparqlFor for
// Q155653 (千と千尋の神隠し), Q116687945 (怪物), Q485983 (シュレック2) and
// Q117663112 (PERFECT DAYS), taken in December 2026
final _sparql = File('test/fixtures/wikidata/sparql.json').readAsStringSync();

// the cases shared with core/diary, made from wbgetentities
final _shared =
    jsonDecode(File('core/testdata/wikidata.json').readAsStringSync()) as Map;

DiaryRow _expected(String item, String typed) {
  final c = (_shared['works'] as List)
      .firstWhere((c) => c['item'] == item && c['typed'] == typed) as Map;
  return (c['expect'] as Map).cast<String, Object?>();
}

String _search(List<String> ids) => jsonEncode({
      'batchcomplete': true,
      'query': {
        'search': [
          for (final id in ids) {'ns': 0, 'title': id},
        ],
      },
    });

const _entity = 'http://www.wikidata.org/entity/';

Map<String, Object?> _row(String property, Map<String, Object?> value,
        {String? precision}) =>
    {
      'item': {'type': 'uri', 'value': '${_entity}Q109300544'},
      'field': {'type': 'uri', 'value': '$_entity$property'},
      'value': value,
      'rank': {'type': 'uri', 'value': 'http://wikiba.se/ontology#NormalRank'},
      if (precision != null)
        'precision': {'type': 'literal', 'value': precision},
    };

class _Server {
  _Server({
    this.ids = const ['Q117663112', 'Q155653', 'Q485983'],
    this.byStart = const [],
    this.articles = const {},
    this.sparql,
  });

  List<String> ids;
  // found by the start of their names
  List<String> byStart;
  // the query of the answer of Japanese Wikipedia
  Map<String, Object?> articles;
  // hosts out of reach
  Set<String> down = const {};
  String? sparql;
  final requests = <http.Request>[];
  int status = 200;
  Map<String, String> headers = const {};
  Completer<void>? hold;

  late final client = MockClient((request) async {
    requests.add(request);
    await hold?.future;
    if (down.contains(request.url.host)) throw const SocketException('off');
    if (status != 200) return http.Response('', status, headers: headers);
    final String body;
    if (request.url.host == 'query.wikidata.org') {
      body = sparql ?? _sparql;
    } else if (request.url.host == 'ja.wikipedia.org') {
      body = jsonEncode({'batchcomplete': true, 'query': articles});
    } else if (request.url.queryParameters['action'] == 'wbsearchentities') {
      body = jsonEncode({
        'search': [
          for (final id in byStart) {'id': id},
        ],
      });
    } else {
      body = _search(ids);
    }
    return http.Response.bytes(utf8.encode(body), 200);
  });
}

void main() {
  test('sends only the title, as words, with the app named', () async {
    final server = _Server();
    final search = WikidataSearch(client: server.client);
    await search.search('PERFECT DAYS -intitle:"x" OR');
    final first = server.requests.first;
    expect(first.url.host, 'www.wikidata.org');
    // lowercase, so that OR isn't an operator
    expect(first.url.queryParameters['srsearch'],
        startsWith('perfect days intitle x or haswbstatement:P31=Q11424|'));
    expect(first.url.queryParameters, isNot(contains('maxlag')));
    expect(first.headers['User-Agent'], WikidataSearch.userAgent);
    final second = server.requests.last;
    expect(second.url.host, 'query.wikidata.org');
    expect(second.url.queryParameters['query'],
        contains('VALUES ?item { wd:Q117663112 wd:Q155653 wd:Q485983 }'));
  });

  test('the SPARQL has no variable in a property path', () {
    // query.wikidata.org refuses ?p/wikibase:x; the answers here are canned
    final query = WikidataSearch.sparqlFor(['Q1']);
    expect(RegExp(r'\?\w+/').hasMatch(query), isFalse);
    expect(RegExp(r'/\?\w+').hasMatch(query), isFalse);
  });

  test('a long text pasted is cut', () async {
    final server = _Server();
    await WikidataSearch(client: server.client).search('亜' * 300);
    final words = server.requests.first.url.queryParameters['srsearch']!
        .split(' haswbstatement')
        .first;
    expect(words, '亜' * 100);
  });

  test('the SPARQL rows make the works wbgetentities makes', () async {
    final search = WikidataSearch(client: _Server().client);
    for (final typed in ['パーフェクトデイズ', '千と千']) {
      final item = typed == '千と千' ? 'Q155653' : 'Q117663112';
      final works = await search.search(typed);
      expect(works!.first.work, _expected(item, typed), reason: typed);
    }
  });

  test('directors by the number of their items, the same each time', () async {
    final search = WikidataSearch(client: _Server().client);
    final works = await search.search('シュレック');
    final shrek = works!.firstWhere((w) => w.work['title'] == 'シュレック2').work;
    final expected = Map.of(_expected('Q485983', 'シュレック'));
    expect(shrek['creators'], 'ケリー・アズベリー、アンドリュー・アダムソン、コンラッド・ヴァーノン');
    expect((shrek..remove('creators')), expected..remove('creators'));
  });

  test('the best first, items not found left out', () async {
    final server = _Server(ids: ['Q485983', 'Q117663112', 'Q999']);
    final works =
        await WikidataSearch(client: server.client).search('パーフェクトデイズ');
    // the other has nothing of what was typed
    expect([for (final w in works!) w.work['title']], ['PERFECT DAYS']);
    expect(works.first.names, ['PERFECT DAYS', 'パーフェクトデイズ', 'Perfect Days']);
    expect(works.first.id, 'Q117663112');
  });

  test('a short title or one of only signs asks nothing', () async {
    final server = _Server();
    final search = WikidataSearch(client: server.client);
    expect(await search.search('怪'), isEmpty);
    expect(await search.search('・・・!!'), isEmpty);
    expect(server.requests, isEmpty);
  });

  test('the same title is asked once, in other kana again', () async {
    final server = _Server();
    final search = WikidataSearch(client: server.client);
    await search.search('Perfect Days');
    final works = await search.search(' perfect days ');
    expect(server.requests, hasLength(4));
    expect(works!.first.work['title'], 'PERFECT DAYS');
    await search.search('ぱーふぇくとでいず');
    await search.search('パーフェクトデイズ');
    expect(server.requests, hasLength(12));
  });

  test('a word in hiragana is looked for in katakana too', () async {
    final server = _Server();
    await WikidataSearch(client: server.client).search('しゅれっく 2');
    final words = server.requests
        .firstWhere((r) => r.url.queryParameters.containsKey('srsearch'));
    expect(words.url.queryParameters['srsearch'],
        startsWith('(しゅれっく OR シュレック) 2 haswbstatement:'));
    final articles =
        server.requests.firstWhere((r) => r.url.host == 'ja.wikipedia.org');
    expect(articles.url.queryParameters['gpssearch'], 'シュレック 2');
    expect(articles.headers['User-Agent'], WikidataSearch.userAgent);
  });

  test('nothing found asks no details', () async {
    final server = _Server(ids: []);
    expect(await WikidataSearch(client: server.client).search('ない映画'), isEmpty);
    expect(server.requests, hasLength(3));
    expect(server.requests.where((r) => r.url.host == 'query.wikidata.org'),
        isEmpty);
  });

  test('a title begun finds works by the start of their names', () async {
    final server = _Server(ids: ['Q485983'], byStart: ['Q155653', 'Q485983']);
    final works = await WikidataSearch(client: server.client).search('千と千');
    expect([for (final w in works!) w.work['title']], ['千と千尋の神隠し']);
    expect(server.requests.last.url.queryParameters['query'],
        contains('VALUES ?item { wd:Q485983 wd:Q155653 }'));
  });

  test('a short name by a redirect of Wikipedia, with what is made from it',
      () async {
    final server = _Server(ids: [], articles: {
      'redirects': [
        {'index': 2, 'from': 'せんちひ', 'to': '千と千尋の神隠し'},
      ],
      'pages': [
        {
          'index': 1,
          'title': '戦地',
          'pageprops': {'wikibase_item': 'Q1'},
        },
        {
          'index': 2,
          'title': '千と千尋の神隠し',
          'pageprops': {'wikibase_item': 'Q155653'},
        },
      ],
    });
    final works = await WikidataSearch(client: server.client).search('せんちひ');
    expect(works!.first.work['title'], '千と千尋の神隠し');
    final query = server.requests.last.url.queryParameters['query']!;
    // 戦地 has nothing to do with it
    expect(query, contains('VALUES ?source { wd:Q155653 }'));
    expect(query, contains('INCLUDE %items'));
  });

  test('Wikipedia out of reach leaves what Wikidata finds, for now', () async {
    final server = _Server()..down = {'ja.wikipedia.org'};
    final search = WikidataSearch(client: server.client);
    expect(await search.search('千と千'), isNotEmpty);
    expect(server.requests, hasLength(4));
    server.down = const {};
    // asked again, as it lacked something
    expect(await search.search('千と千'), isNotEmpty);
    expect(server.requests, hasLength(8));
  });

  test('unknown values are no values; a series by its start', () async {
    final sparql = jsonEncode({
      'results': {
        'bindings': [
          _row('P31', {'type': 'uri', 'value': '${_entity}Q5398426'}),
          _row('P1814', {
            'type': 'uri',
            'value': 'http://www.wikidata.org/.well-known/genid/0123',
          }),
          _row(
              'P580',
              {
                'type': 'literal',
                'datatype': 'http://www.w3.org/2001/XMLSchema#dateTime',
                'value': '2016-10-11T00:00:00Z',
              },
              precision: '11'),
          {
            'item': {'type': 'uri', 'value': '${_entity}Q109300544'},
            'field': {'type': 'literal', 'value': 'label'},
            'value': {
              'type': 'literal',
              'xml:lang': 'ja',
              'value': '逃げるは恥だが役に立つ',
            },
          },
        ],
      },
    });
    final server = _Server(ids: ['Q109300544'], sparql: sparql);
    final works =
        await WikidataSearch(client: server.client).search('逃げるは恥だが役に立つ');
    expect(works!.single.work, {
      'kind': 'drama',
      'title': '逃げるは恥だが役に立つ',
      'year': 2016,
      'external_ids': {'wikidata': 'Q109300544'},
    });
  });

  test('429 waits as asked, at least ten seconds', () async {
    var now = DateTime(2026, 12, 21);
    final server = _Server()
      ..status = 429
      ..headers = {'retry-after': '30'};
    final search = WikidataSearch(client: server.client, clock: () => now);
    expect(await search.search('怪物'), isNull);
    server.status = 200;
    now = now.add(const Duration(seconds: 29));
    expect(await search.search('夜明けのすべて'), isNull);
    expect(server.requests, hasLength(3));
    now = now.add(const Duration(seconds: 2));
    expect(await search.search('夜明けのすべて'), isNotEmpty);
  });

  test('Retry-After as a date, and server errors, wait too', () async {
    var now = DateTime.utc(2026, 12, 21, 12);
    final server = _Server()
      ..status = 503
      ..headers = {'retry-after': 'Mon, 21 Dec 2026 12:02:00 GMT'};
    final search = WikidataSearch(client: server.client, clock: () => now);
    expect(await search.search('怪物'), isNull);
    server.status = 200;
    now = now.add(const Duration(seconds: 119));
    expect(await search.search('怪物'), isNull);
    now = now.add(const Duration(seconds: 2));
    expect(await search.search('怪物'), isNotEmpty);

    server
      ..status = 500
      ..headers = const {};
    expect(await search.search('夜明けのすべて'), isNull);
    server.status = 200;
    now = now.add(const Duration(seconds: 9));
    expect(await search.search('夜明けのすべて'), isNull);
    now = now.add(const Duration(seconds: 2));
    expect(await search.search('夜明けのすべて'), isNotNull);
  });

  test('a Retry-After that is neither waits ten seconds', () async {
    var now = DateTime.utc(2026, 12, 21, 12);
    final server = _Server()
      ..status = 429
      ..headers = {'retry-after': 'soon'};
    final search = WikidataSearch(client: server.client, clock: () => now);
    expect(await search.search('怪物'), isNull);
    server.status = 200;
    now = now.add(const Duration(seconds: 9));
    expect(await search.search('怪物'), isNull);
    expect(server.requests, hasLength(3));
    now = now.add(const Duration(seconds: 2));
    expect(await search.search('怪物'), isNotEmpty);
  });

  test('a new search ends the one before', () async {
    final server = _Server()..hold = Completer<void>();
    final search = WikidataSearch(client: server.client);
    final first = search.search('怪物');
    await Future<void>.delayed(Duration.zero);
    server.hold!.complete();
    server.hold = null;
    final second = search.search('パーフェクトデイズ');
    expect(await first, isNull);
    expect((await second)!.first.work['title'], 'PERFECT DAYS');
  });

  test('a failure gives null, not nothing found', () async {
    final search = WikidataSearch(
        client: MockClient((_) async => throw const SocketException('off')));
    expect(await search.search('怪物'), isNull);
  });
}
