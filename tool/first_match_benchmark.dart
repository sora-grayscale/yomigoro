// Opt in with flutter test --no-pub -r expanded tool/first_match_benchmark.dart.
// Sends these public titles to the live catalogs. Measures time to the first
// selectable matches, excluding Flutter layout and cover downloads.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/resources/japanese_book_search.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';

void main() {
  test('first Japanese search matches over the network', () async {
    final quick = JapaneseQuickSearch();
    addTearDown(quick.close);
    final service = JapaneseBookSearch(
      NDLSearchService(
          backoff: const [], searchTimeout: const Duration(seconds: 10)),
      quick,
    );
    const titles = ['葬送のフリーレン', '容疑者Xの献身', 'ノルウェイの森'];
    final times = <int>[];
    for (final title in titles) {
      if (title != titles.first) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      final token = NDLSearchToken();
      final watch = Stopwatch()..start();
      void record(JapaneseMatches? matches) {
        if (!watch.isRunning || matches == null) return;
        final usable = matches.items.where(
            (m) => m.base > 0 || matches.sources.containsKey(m.result.isbn));
        if (usable.isEmpty) return;
        watch.stop();
        times.add(watch.elapsedMilliseconds);
        final first = usable.first.result;
        stdout.writeln(
            '$title  ${times.last} ms  ${matches.sources[first.isbn] ?? "NDL"}  ${usable.length} candidates  ${first.title} ${first.volume ?? ""}');
        token.cancel();
      }

      final result = await service.search(
          text: title,
          mode: NDLSearchMode.general,
          token: token,
          onStatus: (_) {},
          onPreview: record);
      record(result);
      if (watch.isRunning) stdout.writeln('$title  no matches');
    }
    times.sort();
    if (times.length == titles.length) {
      stdout.writeln('Median: ${times[times.length ~/ 2]} ms');
    }
    expect(times, hasLength(titles.length));
  }, timeout: const Timeout(Duration(minutes: 1)));
}
