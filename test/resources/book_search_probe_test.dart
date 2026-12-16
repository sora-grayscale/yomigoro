import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/model/japan_search.dart';

import '../../tool/book_search_probe.dart' as probe;

void main() {
  test(
      'Rakuten compares the same ten results without leaking the access key into the URL',
      () {
    final lite =
        probe.rakutenRequest('葬送のフリーレン 13', 'id', 'test-key', lite: true);
    final full =
        probe.rakutenRequest('葬送のフリーレン 13', 'id', 'test-key', lite: false);
    expect(lite.url.host, 'openapi.rakuten.co.jp');
    expect(lite.url.queryParameters['title'], '葬送のフリーレン 13');
    expect(lite.url.queryParameters['hits'], '10');
    expect(lite.url.queryParameters['formatVersion'], '2');
    expect(lite.url.queryParameters,
        {...full.url.queryParameters, 'elements': 'count,title,author,isbn'});
    expect(lite.url.toString(), isNot(contains('test-key')));
    expect(lite.headers['accessKey'], 'test-key');
    expect(lite.followRedirects, false);
  });

  test('Rakuten formatVersion 2 keeps one valid ISBN per edition', () {
    final books = probe.rakutenBooks([
      for (final isbn in ['4062748681', '9784062748681', '9784062748680', null])
        {'title': 'ノルウェイの森 上', 'author': '村上春樹', 'isbn': isbn},
    ]);
    expect(books.single.isbn, '9784062748681');
  });

  test(
      'Japan Search filters video, keeps volume and distinguishes special editions',
      () {
    final books = japanSearchBooks([
      for (final type in ['映像資料', '図書'])
        {
          'bibnl-rdf:RDF': {
            'dcndl:BibResource': {
              'dcndl:materialType_rdfs:label-s': type,
              'rdfs:seeAlso_rdf:resource-u': [
                'http://id.ndl.go.jp/jpno/23614256',
                'http://iss.ndl.go.jp/isbn/9784099430962'
              ],
              'dc:title': {
                'rdf:Description': {'rdf:value-s': '葬送のフリーレン'}
              },
              'dcndl:volume': {
                'rdf:Description': {'rdf:value-s': 'Vol. 6'}
              },
              'dcndl:edition-s': '特装版',
              'dc:creator-s': ['山田鐘人 原作', 'アベツカサ 作画'],
            }
          }
        }
    ]).toList();
    expect(books.single.volume, 'Vol. 6');
    expect(books.single.edition, '特装版');
    expect(books.single.authors, hasLength(2));
    expect(books.single.isbn, '9784099430962');
    expect(
        japanSearchBooks([
          {
            'bibnl-rdf:RDF': {
              'dcndl:BibResource': {
                'dcndl:materialType_rdfs:label-s': '映像資料',
                'dc:creator-s': 'A',
                'dc:title': {
                  'rdf:Description': {'rdf:value-s': 'T'}
                },
                'rdfs:seeAlso_rdf:resource-u':
                    'http://iss.ndl.go.jp/isbn/9784099430962'
              }
            }
          }
        ]),
        isEmpty);
  });
}
