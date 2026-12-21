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

class _Server {
  _Server({this.ids = const ['Q117663112', 'Q155653', 'Q485983']});

  List<String> ids;
  final requests = <http.Request>[];
  int status = 200;
  Map<String, String> headers = const {};
  Completer<void>? hold;

  late final client = MockClient((request) async {
    requests.add(request);
    await hold?.future;
    if (status != 200) return http.Response('', status, headers: headers);
    final body =
        request.url.host == 'query.wikidata.org' ? _sparql : _search(ids);
    return http.Response.bytes(utf8.encode(body), 200);
  });
}

void main() {
  test('sends only the title, as words, with the app named', () async {
    final server = _Server();
    final search = WikidataSearch(client: server.client);
    await search.search('PERFECT DAYS -intitle:"x"');
    final first = server.requests.first;
    expect(first.url.host, 'www.wikidata.org');
    expect(first.url.queryParameters['srsearch'],
        startsWith('PERFECT DAYS intitle x haswbstatement:P31=Q11424|'));
    expect(first.url.queryParameters, isNot(contains('maxlag')));
    expect(first.headers['User-Agent'], WikidataSearch.userAgent);
    final second = server.requests.last;
    expect(second.url.host, 'query.wikidata.org');
    expect(second.url.queryParameters['query'],
        contains('VALUES ?item { wd:Q117663112 wd:Q155653 wd:Q485983 }'));
  });

  test('the SPARQL rows make the works wbgetentities makes', () async {
    final search = WikidataSearch(client: _Server().client);
    for (final typed in ['パーフェクトデイズ', '千と千']) {
      final item = typed == '千と千' ? 'Q155653' : 'Q117663112';
      final works = await search.search(typed);
      expect(works.first.work, _expected(item, typed), reason: typed);
    }
  });

  test('directors in an order of their own, the same each time', () async {
    final search = WikidataSearch(client: _Server().client);
    final works = await search.search('シュレック');
    final shrek = works.firstWhere((w) => w.work['title'] == 'シュレック2').work;
    final expected = Map.of(_expected('Q485983', 'シュレック'));
    expect(shrek['creators'], 'ケリー・アズベリー、アンドリュー・アダムソン、コンラッド・ヴァーノン');
    expect((shrek..remove('creators')), expected..remove('creators'));
  });

  test('the best first, items not found left out', () async {
    final server = _Server(ids: ['Q485983', 'Q117663112', 'Q999']);
    final works =
        await WikidataSearch(client: server.client).search('パーフェクトデイズ');
    expect(
        [for (final w in works) w.work['title']], ['PERFECT DAYS', 'シュレック2']);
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

  test('the same title folded is asked once', () async {
    final server = _Server();
    final search = WikidataSearch(client: server.client);
    await search.search('パーフェクトデイズ');
    final works = await search.search('ぱーふぇくと でいず');
    expect(server.requests, hasLength(2));
    expect(works.first.work['title'], 'PERFECT DAYS');
  });

  test('nothing found asks no details', () async {
    final server = _Server(ids: []);
    expect(await WikidataSearch(client: server.client).search('ない映画'), isEmpty);
    expect(server.requests, hasLength(1));
  });

  test('429 waits as asked, at least ten seconds', () async {
    var now = DateTime(2026, 12, 21);
    final server = _Server()
      ..status = 429
      ..headers = {'retry-after': '30'};
    final search = WikidataSearch(client: server.client, clock: () => now);
    expect(await search.search('怪物'), isEmpty);
    server.status = 200;
    now = now.add(const Duration(seconds: 29));
    expect(await search.search('夜明けのすべて'), isEmpty);
    expect(server.requests, hasLength(1));
    now = now.add(const Duration(seconds: 2));
    expect(await search.search('夜明けのすべて'), isNotEmpty);
  });

  test('a new search ends the one before', () async {
    final server = _Server()..hold = Completer<void>();
    final search = WikidataSearch(client: server.client);
    final first = search.search('怪物');
    await Future<void>.delayed(Duration.zero);
    server.hold!.complete();
    server.hold = null;
    final second = search.search('パーフェクトデイズ');
    expect(await first, isEmpty);
    expect((await second).first.work['title'], 'PERFECT DAYS');
  });

  test('a failure gives nothing', () async {
    final search = WikidataSearch(
        client: MockClient((_) async => throw const SocketException('off')));
    expect(await search.search('怪物'), isEmpty);
  });
}
