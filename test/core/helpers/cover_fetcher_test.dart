import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/model/book.dart';

final _cover = Uint8List.fromList(List.filled(600, 7));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Map<int, Book> books;
  late List<String> requested;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cover_fetcher_test');
    books = {
      1: Book(
        id: 1,
        title: '本',
        author: '著者',
        status: BookStatus.forLater,
        readings: [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026),
      ),
    };
    requested = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  CoverFetcher fetcher(Map<String, http.Response> answers) => CoverFetcher(
        directory: dir,
        getBook: (id) async => books[id],
        saveBook: (book) async => books[book.id!] = book,
        blurHash: (_) async => 'hash',
        client: MockClient((request) async {
          requested.add(request.url.toString());
          return answers[request.url.toString()] ??
              http.Response('not found', 404);
        }),
      );

  test('saves the first cover there is with the book', () async {
    final covers =
        fetcher({'https://b/2.jpg': http.Response.bytes(_cover, 200)});
    final pending = <Set<int>>[];
    covers.pending.addListener(() => pending.add(covers.pending.value));

    final covered = CoverFetcher.covered.first;
    final book = await covers.fetch(1, ['https://a/1.jpg', 'https://b/2.jpg']);
    expect((await covered).id, 1);
    expect(File('${dir.path}/1.jpg.part').existsSync(), false);

    expect(requested, ['https://a/1.jpg', 'https://b/2.jpg']);
    expect(book?.hasCover, true);
    expect(books[1]!.hasCover, true);
    expect(books[1]!.blurHash, 'hash');
    expect(File('${dir.path}/1.jpg').readAsBytesSync(), _cover);
    expect(pending, [
      {1},
      <int>{},
    ]);
  });

  test('a blank image is no cover', () async {
    final covers = fetcher({
      'https://a/1.jpg': http.Response.bytes(List.filled(40, 0), 200),
    });

    expect(await covers.fetch(1, ['https://a/1.jpg']), null);
    expect(books[1]!.hasCover, false);
    expect(File('${dir.path}/1.jpg').existsSync(), false);
  });

  test('a cover set or a book deleted in the meantime is kept', () async {
    final covers =
        fetcher({'https://a/1.jpg': http.Response.bytes(_cover, 200)});

    books[1] = books[1]!.copyWith(hasCover: true, blurHash: 'mine');
    expect(await covers.fetch(1, ['https://a/1.jpg']), null);
    expect(books[1]!.blurHash, 'mine');

    books[1] = books[1]!.copyWith(hasCover: false, deleted: true);
    expect(await covers.fetch(1, ['https://a/1.jpg']), null);
    expect(books[1]!.hasCover, false);
    expect(File('${dir.path}/1.jpg').existsSync(), false);
    expect(dir.listSync(), isEmpty);
  });

  test('covers by ISBN: Hanmoto first, NDL Search last for a Japanese book',
      () {
    expect(CoverFetcher.urlsForISBN('9784101010014'), [
      'https://www.hanmoto.com/bd/img/9784101010014.jpg',
      'https://covers.openlibrary.org/b/isbn/9784101010014-L.jpg?default=false',
      'https://ndlsearch.ndl.go.jp/thumbnail/9784101010014.jpg',
    ]);
    expect(CoverFetcher.urlsForISBN('9780141439518'), [
      'https://covers.openlibrary.org/b/isbn/9780141439518-L.jpg?default=false',
    ]);
  });

  test('a cover of NDL Search is asked for with its Referer', () async {
    late Map<String, String> headers;
    final client = MockClient((request) async {
      headers = request.headers;
      return http.Response.bytes(_cover, 200);
    });
    expect(
      await CoverFetcher.download(
        ['https://ndlsearch.ndl.go.jp/thumbnail/9784101010014.jpg'],
        client: client,
      ),
      _cover,
    );
    expect(headers['Referer'], 'https://ndlsearch.ndl.go.jp/');

    await CoverFetcher.download(
      ['https://www.hanmoto.com/bd/img/9784101010014.jpg'],
      client: client,
    );
    expect(headers.containsKey('Referer'), isFalse);
  });
}
