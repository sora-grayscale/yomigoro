// Run with flutter test --no-pub tool/search_benchmark.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/shelf_search.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/ndl_search_service.dart';

void main() {
  test('search latency without network or request spacing', () async {
    final pages = {
      for (final n in [67, 68])
        (n == 67 ? '1' : '101'): gzip.decode(
          File('test/fixtures/ndl_search/r$n.xml.gz').readAsBytesSync(),
        ),
    };
    var now = DateTime(2026);
    final service = NDLSearchService(
      clock: () => now,
      minSpacing: Duration.zero,
      client: MockClient((r) async =>
          Response.bytes(pages[r.url.queryParameters['idx']]!, 200)),
    );
    final books = List.generate(
        5000,
        (i) => Book(
              id: i,
              title: '日本の文学 第$i巻',
              author: '著者$i',
              status: BookStatus.read,
              readings: [],
              dateAdded: DateTime(2026),
              dateModified: DateTime(2026),
            ));
    // A scan before the shelf has been prepared. Change the text between
    // samples, reusing IDs so the cache stays bounded.
    final scans = <int>[];
    for (var run = 0; run < 7; run++) {
      final fresh = List.generate(
          books.length,
          (i) => books[i].copyWith(
              title: '文学 $run 第$i巻',
              isbn: i == 0 ? '9784062748681' : '9784098501809'));
      final watch = Stopwatch()..start();
      final matches = searchShelf(fresh, '９７８４０６２７４８６８１');
      watch.stop();
      expect(matches.single.book.id, 0);
      if (run >= 2) scans.add(watch.elapsedMicroseconds);
    }
    scans.sort();
    stdout.writeln('cold shelf ISBN median: ${scans[2]} us');
    await prepareShelfSearch(books);
    for (final kind in ['cold', 'repeat', 'shelf']) {
      final times = <int>[];
      for (var i = 0; i < 13; i++) {
        if (kind == 'cold') now = now.add(const Duration(minutes: 11));
        final watch = Stopwatch()..start();
        final count = kind == 'shelf'
            ? searchShelf(books, '文学').length
            : (await service.searchBooks(query: '国宝'))!.items.length;
        watch.stop();
        expect(count, kind == 'shelf' ? 5000 : greaterThan(100));
        if (i >= 2) times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      // ignore: avoid_print
      print('$kind median: ${times[5]} us');
    }
  });
}
