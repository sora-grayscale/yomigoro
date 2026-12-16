import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/ndl_search_service.dart';

// a response of title=容疑者Xの献身, without rdfs:seeAlso, with a copy of the
// paperback and a copy of the hardcover without its ISBN added for the tests
String _fixture() =>
    File('test/fixtures/ndl_keyword_search.xml').readAsStringSync();

void main() {
  group('ndlSearchPageFromXml', () {
    final page = ndlSearchPageFromXml(_fixture());

    test('reads the total number of results', () {
      expect(page.totalResults, 3);
    });

    test('keeps every ISBN once, in the order of NDL Search', () {
      final isbns = page.items.map((e) => e.isbn).toList();
      expect(isbns.whereType<String>().toSet().length,
          isbns.whereType<String>().length);
      expect(
          isbns,
          containsAll(<String?>[
            '9784523266006',
            '9784163238609',
            '9784167110123',
            null,
          ]));
    });

    test('tells editions apart by the series', () {
      NDLSearchResult withIsbn(String isbn) =>
          page.items.firstWhere((e) => e.isbn == isbn);
      final hardcover = withIsbn('9784163238609');
      final paperback = withIsbn('9784167110123');

      expect(hardcover.title, '容疑者Xの献身');
      expect(hardcover.series, null);
      expect(hardcover.publicationYear, 2005);

      expect(paperback.title, '容疑者Xの献身');
      expect(paperback.series, '文春文庫');
      expect(paperback.publicationYear, 2008);
      expect(paperback.authors, ['東野圭吾']);
      expect(paperback.publisher, '文藝春秋');
    });

    test('splits the subtitle at the first separator', () {
      final book = page.items.firstWhere((e) => e.isbn == '9784523266006');
      expect(book.title, '本格ミステリの本流');
      expect(book.subtitle, '本格ミステリ大賞20年を読み解く : 2001-2020');
      expect(book.hasSubtitle, isTrue);
    });
  });

  group('requests to NDL Search', () {
    setUp(NDLSearchService.resetForTesting);

    http.Response ok() => http.Response.bytes(utf8.encode(_fixture()), 200);

    test('ranked results respect mode, cancellation and oldest page expiry',
        () async {
      var now = DateTime(2026);
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return ok();
      });
      NDLSearchService service() => NDLSearchService(
            client: client,
            clock: () => now,
            minSpacing: Duration.zero,
          );
      const query = '容疑者Xの献身';
      final first = await service().searchBooks(query: query);
      expect(first, isNotNull);
      expect(await service().searchBooks(query: query), same(first));
      expect(
          await service()
              .searchBooks(query: query, token: NDLSearchToken()..cancel()),
          isNull);
      now = now.add(const Duration(minutes: 9));
      final title =
          await service().searchBooks(query: query, mode: NDLSearchMode.title);
      expect(title, isNot(same(first)));
      expect(calls, 1);
      now = now.add(const Duration(minutes: 1));
      expect(
          await service().searchBooks(query: query, mode: NDLSearchMode.title),
          isNot(same(title)));
      expect(calls, 2);
    });

    test('shows candidates before the follow-up response', () async {
      final events = <String>[];
      final service = NDLSearchService(
        client: MockClient((_) async {
          events.add('request');
          return ok();
        }),
        minSpacing: Duration.zero,
      );
      final search = await service.searchBooks(
        query: '東野圭吾',
        onPreview: (items) => events.add(items.first.result.title),
      );
      expect(search, isNotNull);
      expect(events, ['request', '容疑者Xの献身', 'request']);
    });

    test('waits longer each time NDL Search limits requests', () async {
      var calls = 0;
      final waits = <Duration>[];
      final statuses = <NDLSearchStatus>[];
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          return calls <= 2 ? http.Response('', 429) : ok();
        }),
        minSpacing: Duration.zero,
        delay: (d) async => waits.add(d),
        random: Random(1),
      );

      final search = await service.searchBooks(
        query: '容疑者Xの献身',
        onStatus: statuses.add,
      );

      expect(search?.items.first.result.title, '容疑者Xの献身');
      expect(calls, 3);
      expect(waits.length, 2);
      // 5 and 15 seconds, give or take a fifth
      expect(waits[0].inMilliseconds, inInclusiveRange(4000, 6000));
      expect(waits[1].inMilliseconds, inInclusiveRange(12000, 18000));
      expect(
        statuses.where((s) => s.retryIn != null).map((s) => s.attempt),
        [1, 2],
      );
    });

    test('honours Retry-After', () async {
      var calls = 0;
      final waits = <Duration>[];
      final service = NDLSearchService(
        client: MockClient((_) async => ++calls == 1
            ? http.Response('', 429, headers: {'retry-after': '7'})
            : ok()),
        minSpacing: Duration.zero,
        delay: (d) async => waits.add(d),
      );
      await service.searchBooks(query: '容疑者Xの献身');
      expect(waits, [const Duration(seconds: 7)]);
    });

    test('asks again soon after NDL Search timed out a slow search', () async {
      var now = DateTime(2026, 12, 10);
      var calls = 0;
      final waits = <Duration>[];
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          // NDL Search answers 429 itself after 60 seconds
          now = now.add(const Duration(seconds: 60));
          return calls == 1 ? http.Response('', 429) : ok();
        }),
        minSpacing: Duration.zero,
        delay: (d) async => waits.add(d),
        clock: () => now,
      );
      await service.searchBooks(query: '容疑者Xの献身');
      expect(waits, [const Duration(seconds: 2)]);
      expect(calls, 2);
    });

    test('a slow 429 after a quick one is asked again too', () async {
      var now = DateTime(2026, 12, 10);
      var calls = 0;
      final waits = <Duration>[];
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          if (calls == 1) return http.Response('', 429);
          if (calls == 2) {
            now = now.add(const Duration(seconds: 60));
            return http.Response('', 429);
          }
          return ok();
        }),
        minSpacing: Duration.zero,
        delay: (d) async => waits.add(d),
        clock: () => now,
        random: Random(1),
      );
      final search = await service.searchBooks(
        query: '容疑者Xの献身',
        mode: NDLSearchMode.title,
      );
      expect(search, isNotNull);
      expect(calls, 3);
      expect(waits.last, const Duration(seconds: 2));
    });

    test('a clock set back does not hold up requests', () async {
      var now = DateTime(2026, 12, 10, 12);
      final waits = <Duration>[];
      final service = NDLSearchService(
        client: MockClient((_) async => ok()),
        delay: (d) async => waits.add(d),
        clock: () => now,
      );
      await service.searchBooks(query: '容疑者Xの献身', mode: NDLSearchMode.title);
      now = now.subtract(const Duration(hours: 1));
      await service.searchBooks(query: '容疑者X', mode: NDLSearchMode.title);
      expect(waits.where((d) => d > const Duration(seconds: 5)), isEmpty);
    });

    test('returns null when NDL Search can not be reached', () async {
      final limited = NDLSearchService(
        client: MockClient((_) async => http.Response('', 429)),
        minSpacing: Duration.zero,
        delay: (_) async {},
      );
      final offline = NDLSearchService(
        client: MockClient(
          (_) async => throw http.ClientException('offline'),
        ),
        minSpacing: Duration.zero,
      );

      for (final service in [limited, offline]) {
        expect(await service.searchBooks(query: '容疑者X'), null);
      }
    });

    test('a cancelled search sends nothing more', () async {
      final token = NDLSearchToken();
      final requested = <Uri>[];
      final service = NDLSearchService(
        client: MockClient((request) async {
          requested.add(request.url);
          token.cancel();
          return http.Response.bytes(
            utf8.encode(
                File('test/fixtures/ndl_no_results.xml').readAsStringSync()),
            200,
          );
        }),
        minSpacing: Duration.zero,
      );

      final search = await service.searchBooks(query: '東野圭吾', token: token);
      expect(search, null);
      expect(requested.length, 1);
    });

    test('cancelling a shared request only stops the waiting caller', () async {
      final response = Completer<http.Response>();
      final service = NDLSearchService(
        client: MockClient((_) => response.future),
        minSpacing: Duration.zero,
      );
      final token = NDLSearchToken();
      final original = service.searchBooks(query: '容疑者Xの献身');
      final joined = service.searchBooks(query: '容疑者Xの献身', token: token);
      token.cancel();
      expect(await joined.timeout(const Duration(seconds: 2)), isNull);
      response.complete(ok());
      expect(await original, isNotNull);
    });

    test('cancelling stops the wait after a 429 at once', () async {
      final token = NDLSearchToken();
      var calls = 0;
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          return http.Response('', 429);
        }),
        minSpacing: Duration.zero,
        // a wait that never ends by itself
        delay: (_) => Completer<void>().future,
      );

      final search = service.searchBooks(
        query: '容疑者Xの献身',
        token: token,
        onStatus: (status) {
          if (status.retryIn != null) token.cancel();
        },
      );
      expect(await search.timeout(const Duration(seconds: 5)), null);
      expect(calls, 1);
    });

    test('says it is searching again after waiting', () async {
      var calls = 0;
      final statuses = <NDLSearchStatus>[];
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          return calls == 1 ? http.Response('', 429) : ok();
        }),
        minSpacing: Duration.zero,
        delay: (_) async {},
      );

      await service.searchBooks(query: '容疑者Xの献身', onStatus: statuses.add);
      final waiting = statuses.indexWhere((s) => s.retryIn != null);
      expect(waiting, isNot(-1));
      expect(statuses[waiting + 1].retryIn, null);
    });

    test('a search joining a cancelled one sends its own request', () async {
      final token = NDLSearchToken();
      final waited = Completer<void>();
      var calls = 0;
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          return calls == 1 ? http.Response('', 429) : ok();
        }),
        minSpacing: Duration.zero,
        delay: (_) {
          if (!waited.isCompleted) waited.complete();
          return Completer<void>().future;
        },
      );

      final first = service.searchBooks(query: '容疑者Xの献身', token: token);
      await waited.future;
      final second = service.searchBooks(query: '容疑者Xの献身');
      final third = service.searchBooks(query: '容疑者Xの献身');
      token.cancel();

      expect(await first, null);
      final search = await second.timeout(const Duration(seconds: 5));
      expect(search?.items.first.result.title, '容疑者Xの献身');
      expect(await third, isNotNull);
      // the cancelled request and one sent again for both
      expect(calls, 2);
    });

    test('the same search twice at once is sent once', () async {
      var calls = 0;
      final service = NDLSearchService(
        client: MockClient((_) async {
          calls++;
          await Future.delayed(const Duration(milliseconds: 20));
          return ok();
        }),
        minSpacing: Duration.zero,
      );

      final results = await Future.wait([
        service.searchBooks(query: '容疑者Xの献身'),
        service.searchBooks(query: '容疑者Xの献身'),
      ]);
      expect(calls, 1);
      expect(results.every((r) => r!.items.isNotEmpty), isTrue);

      // and kept for a while
      await service.searchBooks(query: '容疑者Xの献身');
      expect(calls, 1);
    });

    test('sends one request at a time', () async {
      var running = 0;
      var most = 0;
      final service = NDLSearchService(
        client: MockClient((_) async {
          running++;
          most = max(most, running);
          await Future.delayed(const Duration(milliseconds: 10));
          running--;
          return ok();
        }),
        minSpacing: Duration.zero,
      );
      await Future.wait([
        service.searchBooks(query: '容疑者X'),
        service.lookupISBN(isbn: '9784167110123'),
        service.searchBooks(query: '献身', mode: NDLSearchMode.author),
      ]);
      expect(most, 1);
    });
  });

  test('isJapaneseQuery finds kana and kanji', () {
    expect(NDLSearchService.isJapaneseQuery('容疑者Xの献身'), true);
    expect(NDLSearchService.isJapaneseQuery('ノルウェイ'), true);
    expect(NDLSearchService.isJapaneseQuery('ﾉﾙｳｪｲ'), true);
    expect(NDLSearchService.isJapaneseQuery('Norwegian Wood'), false);
    expect(NDLSearchService.isJapaneseQuery('Murakami 1Q84'), false);
  });
}
