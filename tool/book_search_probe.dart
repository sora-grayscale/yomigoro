// Run from the repository root with dart tool/book_search_probe.dart "書名".
// --rakuten compares a small response to the default response (requires
// RAKUTEN_APPLICATION_ID and RAKUTEN_ACCESS_KEY in the environment).
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/japan_search.dart';

Iterable<String> _strings(dynamic value) => (value is List ? value : [value])
    .whereType<String>()
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty);

String? _isbn(Iterable<String> raw) {
  final ids = raw.where(isISBN).map(normalizeISBN).whereType<String>().toSet();
  return ids.length == 1 && ids.single.startsWith('9784') ? ids.single : null;
}

Iterable<NDLSearchResult> rakutenBooks(List items) sync* {
  final seen = <String>{};
  for (final item in items.whereType<Map>()) {
    final isbn = _isbn(_strings(item['isbn']));
    final title = item['title'];
    final authors = _strings(item['author']).toList();
    if (title is! String ||
        title.trim().isEmpty ||
        authors.isEmpty ||
        isbn == null ||
        !seen.add(isbn)) {
      continue;
    }
    yield NDLSearchResult(title: title, authors: authors, isbn: isbn);
  }
}

http.Request rakutenRequest(String title, String appId, String key,
    {required bool lite}) {
  final uri = Uri.https(
      'openapi.rakuten.co.jp', '/services/api/BooksBook/Search/20170404', {
    'applicationId': appId,
    'title': title,
    'format': 'json',
    'formatVersion': '2',
    'outOfStockFlag': '1',
    'hits': '10',
    if (lite) 'elements': 'count,title,author,isbn',
  });
  return http.Request('GET', uri)
    ..followRedirects = false
    ..headers['accessKey'] = key;
}

Future<void> probe(String label, http.Request request, String title,
    {bool rakuten = false}) async {
  final client = http.Client();
  final clock = Stopwatch()..start();
  try {
    final response =
        await client.send(request).timeout(const Duration(seconds: 10));
    final headersMs = clock.elapsedMilliseconds;
    final bytes =
        await response.stream.toBytes().timeout(const Duration(seconds: 10));
    clock.stop();
    if (response.statusCode != 200) {
      stderr.writeln('$label HTTP ${response.statusCode}');
      exitCode = 1;
      return;
    }
    final body = jsonDecode(utf8.decode(bytes)) as Map;
    final rows =
        (rakuten ? body['Items'] ?? body['items'] : body['list']) as List;
    final books =
        (rakuten ? rakutenBooks(rows) : japanSearchBooks(rows)).toList();
    final matches =
        books.where((b) => foldTitle(b.title) == foldTitle(title)).toList();
    stdout.writeln(
        '$label  ヘッダー ${headersMs}ms  受信完了 ${clock.elapsedMilliseconds}ms  ${bytes.length} B');
    stdout.writeln(
        '総件数 ${body[rakuten ? "count" : "hit"] ?? "不明"}  取得 ${rows.length}  日本のISBN・著者あり ${books.length}  書名一致 ${matches.length}');
    for (final b in books) {
      stdout.writeln([b.title, b.volume, b.edition, b.authors.join('、'), b.isbn]
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join('  '));
    }
  } catch (error) {
    // HTTP errors can include the URL and credentials.
    stderr.writeln('$label ${error.runtimeType}');
    exitCode = 1;
  } finally {
    client.close();
  }
}

Future<void> main(List<String> args) async {
  final useRakuten = args.contains('--rakuten');
  final title = args.where((s) => s != '--rakuten').join(' ').trim();
  if (title.isEmpty) {
    stderr.writeln('dart tool/book_search_probe.dart [--rakuten] "書名"');
    exitCode = 64;
    return;
  }
  if (!useRakuten) {
    final url = Uri.https('jpsearch.go.jp', '/api/item/search/bibnl-default',
        {'size': '10', 'keyword': title});
    await probe('Japan Search', http.Request('GET', url), title);
    return;
  }
  final id = Platform.environment['RAKUTEN_APPLICATION_ID']?.trim() ?? '';
  final key = Platform.environment['RAKUTEN_ACCESS_KEY']?.trim() ?? '';
  if (id.isEmpty || key.isEmpty) {
    stderr.writeln('RAKUTEN_APPLICATION_ID と RAKUTEN_ACCESS_KEY が必要です。');
    exitCode = 64;
    return;
  }
  await probe('楽天 軽量', rakutenRequest(title, id, key, lite: true), title,
      rakuten: true);
  if (exitCode != 0) return;
  await Future<void>.delayed(const Duration(seconds: 2));
  await probe('楽天 通常', rakutenRequest(title, id, key, lite: false), title,
      rakuten: true);
}
