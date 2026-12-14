import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/resources/ndl_search_service.dart';

// the recorded answer for 容疑者Xの献身 with the books given another title,
// without ISBNs, which would make them the same books in both answers
http.Response _answer(String title) => http.Response.bytes(
      utf8.encode(File('test/fixtures/ndl_keyword_search.xml')
          .readAsStringSync()
          .replaceAll('容疑者Xの献身', title)
          .replaceAll(
              RegExp(r'<dc:identifier xsi:type="dcndl:ISBN">[^<]*'
                  r'</dc:identifier>'),
              '')),
      200,
    );

void main() {
  setUp(NDLSearchService.resetForTesting);

  NDLSearchService service(List<String> asked) => NDLSearchService(
        client: MockClient((request) async {
          final title = request.url.queryParameters['title'] ?? '';
          asked.add('$title ${request.url.queryParameters['cnt']}');
          // NDL Search finds only the spelling typed
          return _answer(title == '坊っちゃん' ? '坊っちゃん' : '東京坊ちゃん');
        }),
        minSpacing: Duration.zero,
        delay: (_) async {},
      );

  test('finds 坊っちゃん for 坊ちゃん', () async {
    final asked = <String>[];
    final search = await service(asked).searchBooks(query: '坊ちゃん');

    // the other spelling, up to the 500 books NDL Search gives at once
    expect(asked, ['坊ちゃん 100', '坊っちゃん 500']);
    expect(search!.items.first.result.title, '坊っちゃん');
  });

  test('a title found as typed asks nothing more', () async {
    final asked = <String>[];
    final search = await service(asked).searchBooks(query: '坊っちゃん');

    expect(asked, ['坊っちゃん 100']);
    expect(search!.items.first.result.title, '坊っちゃん');
  });
}
