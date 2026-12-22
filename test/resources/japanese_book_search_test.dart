import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/core/helpers/ndl_ranking.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_book_search.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/title_names.dart';

import '../japan_search_fixture.dart';

const _title = '葬送のフリーレン';
const _one = '9784098501809';
const _two = '9784098501816';
const _special = '9784099430962';

NDLSearchResult book(String isbn,
        {String? title, int? pages, String? edition}) =>
    NDLSearchResult(
        title: title ?? _title,
        authors: ['山田鐘人'],
        isbn: isbn,
        pages: pages,
        edition: edition);

http.Response json(Object data) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), 200);

http.Response open() => json({
      'docs': [
        {
          'author_name': ['山田鐘人'],
          'editions': {
            'docs': [
              {
                'title': '$_title 1',
                'language': ['jpn'],
                'isbn': ['4098501805']
              }
            ]
          }
        }
      ]
    });

http.Response ndl() => http.Response.bytes(utf8.encode('''
<rss xmlns:dc="http://purl.org/dc/elements/1.1/"
     xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
     xmlns:dcndl="http://ndl.go.jp/dcndl/terms/">
  <channel><item><dc:title>$_title</dc:title>
  <dc:identifier xsi:type="dcndl:ISBN">$_one</dc:identifier>
  <dc:creator>山田鐘人</dc:creator><dc:publisher>小学館</dc:publisher>
  <dcndl:volume>1</dcndl:volume></item></channel>
</rss>'''), 200);

void main() {
  test('a submitted refinement uses the prefix during the preview cooldown',
      () async {
    var now = DateTime(2026);
    var calls = 0;
    final quick = JapaneseQuickSearch(
        clock: () => now,
        client: MockClient((_) async {
          calls++;
          return japan();
        }));
    await quick.previewTitle('葬送');
    now = now.add(const Duration(milliseconds: 100));
    expect(quick.previewDelay, const Duration(milliseconds: 900));
    final matches = await quick.search('葬送のフリーレン 2', NDLSearchMode.general,
        japanSearch: true);
    expect(matches.single.isbn, _two);
    expect(await quick.search('別の本', NDLSearchMode.general, japanSearch: true),
        isEmpty);
    expect(calls, 1);
    now = now.add(const Duration(milliseconds: 900));
    expect(quick.previewDelay, const Duration(milliseconds: 300));
  });

  test('submit adopts a pending title preview and restores author matches',
      () async {
    final response = Completer<http.Response>();
    var sent = 0;
    final quick = JapaneseQuickSearch(client: MockClient((_) {
      sent++;
      return response.future;
    }));
    final typing = quick.previewTitle('山田鐘人');
    final submitted =
        quick.search('山田鐘人', NDLSearchMode.general, japanSearch: true);
    response.complete(japan());
    await typing;
    expect(await submitted, hasLength(2));
    expect(sent, 1);
    expect(quick.titleSuggestions('山田鐘人'), isEmpty);
    expect(quick.titleSuggestions('葬送のフリーレン ２巻').single.isbn, _two);
  });

  test('a late cancelled preview does not populate the cache', () async {
    final response = Completer<http.Response>();
    final quick =
        JapaneseQuickSearch(client: MockClient((_) => response.future));
    final typing = quick.previewTitle('葬送');
    quick.cancelPreview();
    response.complete(japan());
    await typing;
    expect(quick.titleSuggestions('葬送'), isEmpty);
  });

  setUp(NDLSearchService.resetForTesting);
  test(
      'an extra catalog breaks a tie but cannot promote a weaker title or special edition',
      () {
    final query = SearchQuery.parse(_title);
    final books = [
      book(_two),
      book(_one),
      book(_special, edition: '特装版'),
      book('9784061848931', title: '$_title 関連書')
    ];
    final first = NDLRankedSearch(
        items: rankNDLResults(books, query),
        total: 300,
        next: const NDLSearchParams(title: _title));
    final merged = JapaneseMatches.merge(query,
        ndl: first,
        japan: [book('4098501805', pages: 177), books.last, books[2]],
        open: [books.last, books[2]]);
    expect(merged.items.map((e) => e.result.isbn),
        [_one, _two, _special, '9784061848931']);
    expect(merged.items.first.result.pages, 177);
    expect(merged.ndl, same(first));
    expect(merged.sources, isEmpty);
  });

  for (final japanFirst in [true, false]) {
    test(
        'overlapping requests, incremental display and cached union (Japan first: $japanFirst)',
        () async {
      final primary = Completer<http.Response>();
      final a = Completer<http.Response>();
      final b = Completer<http.Response>();
      final both = Completer<void>();
      final hosts = <String>{};
      final client = MockClient((req) async {
        final host = req.url.host;
        hosts.add(host);
        if (hosts.length == 3 && !both.isCompleted) both.complete();
        if (host == 'jpsearch.go.jp') return a.future;
        if (host == 'openlibrary.org') return b.future;
        return primary.future;
      });
      final service = JapaneseBookSearch(NDLSearchService(client: client),
          JapaneseQuickSearch(client: client));
      final updates = <JapaneseMatches>[];
      final first = Completer<void>();
      Future<JapaneseMatches?> run() => service.search(
          text: _title,
          mode: NDLSearchMode.general,
          token: NDLSearchToken(),
          onStatus: (_) {},
          onPreview: (matches) {
            updates.add(matches);
            if (!first.isCompleted) first.complete();
          });
      final pending = run();
      await both.future.timeout(const Duration(seconds: 2));
      if (japanFirst) {
        a.complete(japan());
      } else {
        b.complete(open());
      }
      await first.future.timeout(const Duration(seconds: 2));
      expect(updates.first.items.length, japanFirst ? 2 : 1);
      primary.complete(ndl());
      if (japanFirst) {
        b.complete(open());
      } else {
        a.complete(japan());
      }
      final result = (await pending)!;
      expect(result.items.map((e) => e.result.isbn), [_one, _two]);
      expect(result.items.first.result.publisher, '小学館');
      expect(result.items.first.result.pages, 177);
      expect(result.items.first.result.publicationDate, '2020-08');
      expect(result.sources, {_two: 'Japan Search'});
      expect(await run(), same(result));
    });
  }

  test(
      'volume filter is applied before previews even when NDL and Open Library fail',
      () async {
    final client = MockClient((req) async =>
        req.url.host == 'jpsearch.go.jp' ? japan() : http.Response('', 503));
    final result = await JapaneseBookSearch(NDLSearchService(client: client),
            JapaneseQuickSearch(client: client))
        .search(
            text: '$_title 2巻',
            mode: NDLSearchMode.general,
            token: NDLSearchToken(),
            onStatus: (_) {},
            onPreview: (p) => expect(p.items.single.result.isbn, _two));
    expect(result!.ndl, isNull);
    expect(result.items.single.result.volume, 'VOL.2');
  });

  testWidgets('no fixed delay for a new title or a volume refinement',
      (tester) async {
    NDLSearchService.resetForTesting();
    final pending = Completer<http.Response>();
    final hosts = <String>[];
    final client = MockClient((request) async {
      hosts.add(request.url.host);
      if (request.url.host == 'jpsearch.go.jp') return japan();
      return pending.future;
    });
    final quick = JapaneseQuickSearch(client: client);
    final search = JapaneseBookSearch(NDLSearchService(client: client), quick);
    final previews = <JapaneseMatches>[];
    Future<JapaneseMatches?> run(String text, NDLSearchToken token) =>
        search.search(
            text: text,
            mode: NDLSearchMode.general,
            token: token,
            onStatus: (_) {},
            onPreview: previews.add);

    final token = NDLSearchToken();
    final first = run(_title, token);
    // Flush asynchronous work without advancing the test clock.
    await tester.pump(Duration.zero);
    await tester.pump();
    expect(
        hosts,
        containsAll(
            ['ndlsearch.ndl.go.jp', 'jpsearch.go.jp', 'openlibrary.org']));
    expect(previews.single.items, hasLength(2));
    token.cancel();
    await tester.pump();
    expect(await first, isNull);

    previews.clear();
    final secondToken = NDLSearchToken();
    final second = run('$_title 2巻', secondToken);
    await tester.pump(Duration.zero);
    await tester.pump();
    expect(previews.single.items.single.result.isbn, _two);
    expect(hosts.where((host) => host == 'jpsearch.go.jp'), hasLength(1));
    expect(
        quick.cachedVolume(
            SearchQuery.parse('$_title 12巻'), NDLSearchMode.general),
        isEmpty);
    expect(
        quick.cachedVolume(
            SearchQuery.parse('$_title 2巻'), NDLSearchMode.author),
        isEmpty);
    secondToken.cancel();
    pending.complete(http.Response('', 503));
    await tester.pump();
    expect(await second, isNull);
    await tester.pump(const Duration(seconds: 2));
  });

  test('cancel stops waiting and late responses cannot update the screen',
      () async {
    final token = NDLSearchToken();
    final waiting = Completer<http.Response>();
    final client = MockClient((req) async {
      if (req.url.host == 'jpsearch.go.jp') token.cancel();
      return waiting.future;
    });
    final result = await JapaneseBookSearch(NDLSearchService(client: client),
            JapaneseQuickSearch(client: client))
        .search(
            text: _title,
            mode: NDLSearchMode.general,
            token: token,
            onStatus: (_) {},
            onPreview: (_) => fail('late update'))
        .timeout(const Duration(seconds: 1));
    expect(result, isNull);
    waiting.complete(japan());
    await Future<void>.delayed(Duration.zero);
  });

  Future<JapaneseMatches?> searchWith(http.Client client, String text,
          {List<JapaneseMatches>? previews, bool names = true}) =>
      JapaneseBookSearch(NDLSearchService(client: client),
              JapaneseQuickSearch(client: client),
              names: names ? TitleNames(client: client) : null)
          .search(
              text: text,
              mode: NDLSearchMode.general,
              token: NDLSearchToken(),
              onStatus: (_) {},
              onPreview: (p) => previews?.add(p));

  test('a volume is looked for in the whole series', () async {
    String? size;
    final client = MockClient((req) async {
      if (req.url.host != 'jpsearch.go.jp') return http.Response('', 503);
      size = req.url.queryParameters['size'];
      return japan();
    });
    final result = await searchWith(client, '$_title 2');
    expect(size, '100');
    expect(result!.items.single.result.isbn, _two);
    expect(result.missingVolume, isFalse);
  });

  test('without the volume there is the series, at once', () async {
    final previews = <JapaneseMatches>[];
    final client = MockClient((req) async =>
        req.url.host == 'jpsearch.go.jp' ? japan() : http.Response('', 503));
    final result = await searchWith(client, '$_title 30', previews: previews);
    expect(previews.first.missingVolume, isTrue);
    expect(result!.missingVolume, isTrue);
    expect(result.items.map((e) => e.result.isbn), [_one, _two]);
  });

  test('a short name finding nothing is searched for by its title', () async {
    final asked = <String>[];
    http.Response wikipedia(Map<String, Object?> redirect,
            [Map<String, Object?> props = const {}]) =>
        json({
          'query': {
            'redirects': [redirect],
            'pages': [
              {'title': redirect['to'], 'pageprops': props}
            ]
          }
        });
    http.Client client(http.Response answer) => MockClient((req) async {
          final host = req.url.host;
          if (host == 'ja.wikipedia.org') {
            asked.add(req.url.queryParameters['titles']!);
            return answer;
          }
          if (host != 'jpsearch.go.jp') return http.Response('', 503);
          return req.url.queryParameters['keyword']!.startsWith(_title)
              ? japan()
              : json({'list': []});
        });
    final found = await searchWith(
        client(wikipedia({'from': 'フリレン', 'to': '$_title' 'シリーズ'})), 'フリレン 2巻');
    expect(asked, ['フリレン']);
    expect(found!.fullName, _title);
    expect(found.items.single.result.isbn, _two);

    // of several meanings, or a part of another article: not taken
    for (final answer in [
      wikipedia({'from': 'フリレン', 'to': _title}, {'disambiguation': ''}),
      wikipedia({'from': 'フリレン', 'to': _title, 'tofragment': '登場人物'}),
    ]) {
      NDLSearchService.resetForTesting();
      expect(await searchWith(client(answer), 'フリレン'), isNull);
    }

    // not asked when the words typed find books
    asked.clear();
    NDLSearchService.resetForTesting();
    final typed = await searchWith(client(json({})), _title);
    expect(typed!.fullName, isNull);
    expect(asked, isEmpty);
  });

  test('the volume of a short name comes before another series', () async {
    final previews = <JapaneseMatches>[];
    http.Response other() => http.Response.bytes(
        utf8.encode(utf8
            .decode(japan().bodyBytes)
            .replaceAll(_title, 'フリレン旅行記')
            .replaceAll('VOL.2', 'VOL.3')),
        200);
    final client = MockClient((req) async {
      switch (req.url.host) {
        case 'ja.wikipedia.org':
          return json({
            'query': {
              'redirects': [
                {'from': 'フリレン', 'to': _title}
              ],
              'pages': [
                {'title': _title}
              ]
            }
          });
        case 'jpsearch.go.jp':
          return req.url.queryParameters['keyword']!.startsWith(_title)
              ? japan()
              : other();
      }
      return http.Response('', 503);
    });
    final result = await searchWith(client, 'フリレン 2', previews: previews);
    expect(result!.items.single.result.title, _title);
    expect(result.items.single.result.isbn, _two);
    // the other series was never shown to be replaced
    expect(previews.where((p) => p.missingVolume), isEmpty);

    NDLSearchService.resetForTesting();
    final none = await searchWith(client, 'フリレン 30');
    expect(none!.missingVolume, isTrue);
    expect(none.fullName, isNull);
    expect(none.items.first.result.title, 'フリレン旅行記');
  });

  test('a word is not sent on when Japan Search was not reached', () async {
    final hosts = <String>{};
    final client = MockClient((req) async {
      hosts.add(req.url.host);
      return http.Response('', 503);
    });
    expect(await searchWith(client, 'フリレン 2'), isNull);
    expect(hosts, contains('jpsearch.go.jp'));
    expect(hosts, isNot(contains('ja.wikipedia.org')));
  });

  test('a book of the very words comes before the full title', () async {
    final late = Completer<http.Response>();
    final named = Completer<void>();
    final client = MockClient((req) async {
      switch (req.url.host) {
        case 'ja.wikipedia.org':
          return json({
            'query': {
              'redirects': [
                {'from': 'フリレン', 'to': _title}
              ]
            }
          });
        case 'jpsearch.go.jp':
          return req.url.queryParameters['keyword']!.startsWith(_title)
              ? japan()
              : json({'list': []});
        case 'ndlsearch.ndl.go.jp':
          return late.future;
      }
      return http.Response('', 503);
    });
    final result = JapaneseBookSearch(NDLSearchService(client: client),
            JapaneseQuickSearch(client: client),
            names: TitleNames(client: client))
        .search(
            text: 'フリレン',
            mode: NDLSearchMode.general,
            token: NDLSearchToken(),
            onStatus: (_) {},
            onPreview: (p) {
              if (p.fullName != null && !named.isCompleted) named.complete();
            });
    await named.future.timeout(const Duration(seconds: 5));
    late.complete(http.Response.bytes(
        utf8.encode(utf8.decode(ndl().bodyBytes).replaceAll(_title, 'フリレン')),
        200));
    final books = (await result)!;
    expect(books.items.first.result.title, 'フリレン');
    expect(books.fullName, isNull);
  });
}
