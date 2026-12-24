import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/ja/shelf_classifier.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/ndl_search_service.dart';

Book _book(int id, String title,
        {String? isbn = '9784101010014', String? tags, String? codes}) =>
    Book(
      id: id,
      title: title,
      author: '著者',
      isbn: isbn,
      tags: tags,
      classification: codes,
      status: BookStatus.read,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

NDLSearchResult _found(String isbn, String? codes) => NDLSearchResult(
    title: '本', authors: const [], isbn: isbn, classification: codes);

final shelf = <int, Book>{};

void main() {
  setUp(shelf.clear);

  test('asks only about books with a Japanese ISBN and no category', () {
    final pending = ShelfClassifier.pending([
      _book(1, 'こころ'),
      _book(2, 'none', isbn: null),
      _book(3, 'English', isbn: '9780141439518'),
      _book(4, 'ないしょ', tags: '非公開'),
      _book(5, '漫画', tags: 'マンガ'),
      _book(6, '済み', codes: ''),
      _book(7, '選んだ')..category = 'novel',
      _book(8, '捨てた').copyWith(deleted: true),
    ]);
    expect(pending.map((e) => e.id), [1]);
  });

  test('one book is asked about for a series, by title and then by ISBN',
      () async {
    final saved = <int, String>{};
    final titles = <String>[];
    final isbns = <String>[];
    late final ShelfClassifier classifier;
    Future<void> run(List<Book> books) {
      for (final book in books) {
        shelf[book.id!] = book;
      }
      return classifier.run(books);
    }

    classifier = ShelfClassifier(
      byTitle: (book) async {
        titles.add(book.title);
        return [
          // another book of the same title
          _found('9784000000000', 'ndc:726.1'),
          if (book.title.startsWith('薬屋')) _found(book.isbn!, 'ndc:913.6'),
        ];
      },
      byISBN: (isbn) async {
        isbns.add(isbn);
        return isbn.endsWith('5')
            ? const BookLookupResult.notFound()
            : BookLookupResult.found(_found(isbn, 'ndc:336'));
      },
      now: (id) async => shelf[id],
      save: (books, {required last}) async {
        for (final book in books) {
          saved[book.id!] = book.classification!;
        }
      },
    );
    await run([
      _book(1, '薬屋のひとりごと 1'),
      _book(2, '薬屋のひとりごと 2'),
      _book(3, 'イシューからはじめよ', isbn: '9784862760852'),
      _book(4, 'どこにもない本', isbn: '9784101010045'),
    ]);
    expect(titles, ['薬屋のひとりごと 1', 'イシューからはじめよ', 'どこにもない本']);
    expect(isbns, ['9784862760852', '9784101010045']);
    // the one not found isn't asked about again
    expect(saved, {1: 'ndc:913.6', 2: 'ndc:913.6', 3: 'ndc:336', 4: ''});
    expect(classifier.progress.value!.running, isFalse);
    expect(classifier.progress.value!.stopped, isFalse);
  });

  test('stops when the catalogs are not reached, and goes on later', () async {
    final saved = <int, String>{};
    var online = false;
    var asked = 0;
    late final ShelfClassifier classifier;
    Future<void> run(List<Book> books) {
      for (final book in books) {
        shelf[book.id!] = book;
      }
      return classifier.run(books);
    }

    classifier = ShelfClassifier(
      byTitle: (_) async => const [],
      byISBN: (isbn) async {
        asked++;
        return online
            ? BookLookupResult.found(_found(isbn, 'ndc:913.6'))
            : const BookLookupResult.failed();
      },
      now: (id) async => shelf[id],
      save: (books, {required last}) async {
        for (final book in books) {
          saved[book.id!] = book.classification!;
        }
      },
    );
    final books = [
      for (var i = 1; i < 6; i++) _book(i, '別の本 その${'あいうえお'[i - 1]}')
    ];
    await run(books);
    expect(asked, 2);
    expect(saved, isEmpty);
    expect(classifier.progress.value!.stopped, isTrue);
    online = true;
    await run(books);
    expect(saved.length, 5);
    expect(classifier.progress.value!.stopped, isFalse);
  });

  test('a volume no catalog has does not leave the others out', () async {
    final saved = <int, String>{};
    final books = [
      _book(1, '薬屋のひとりごと 1', isbn: '9784101010045'),
      _book(2, '薬屋のひとりごと 2'),
      _book(3, '薬屋のひとりごと 3'),
    ];
    final asked = <String>[];
    await ShelfClassifier(
      now: (id) async => books[id - 1],
      byTitle: (_) async => const [],
      byISBN: (isbn) async {
        asked.add(isbn);
        return isbn.endsWith('45')
            ? const BookLookupResult.notFound()
            : BookLookupResult.found(_found(isbn, 'ndc:913.6'));
      },
      save: (books, {required last}) async {
        for (final book in books) {
          saved[book.id!] = book.classification!;
        }
      },
    ).run(books);
    expect(asked.length, 2);
    expect(saved, {1: '', 2: 'ndc:913.6', 3: 'ndc:913.6'});
  });

  test('a book kept from friends meanwhile is not sent', () async {
    final books = [_book(1, 'こころ'), _book(2, '明暗')];
    final titles = <String>[];
    final isbns = <String>[];
    final classifier = ShelfClassifier(
      now: (id) async => books[id - 1],
      byTitle: (book) async {
        titles.add(book.title);
        // while the first one is asked about
        for (final book in books) {
          book.tags = '非公開';
        }
        return const [];
      },
      byISBN: (isbn) async {
        isbns.add(isbn);
        return const BookLookupResult.notFound();
      },
      save: (_, {required last}) async {},
    );
    await classifier.run([_book(1, 'こころ'), _book(2, '明暗')]);
    expect(titles, ['こころ']);
    expect(isbns, isEmpty);
    expect(classifier.progress.value!.running, isFalse);
  });

  test('one that breaks off is not left as if it went on', () async {
    final classifier = ShelfClassifier(
      now: (_) async => throw StateError('no shelf'),
      byTitle: (_) async => const [],
      byISBN: (_) async => const BookLookupResult.notFound(),
      save: (_, {required last}) async {},
    );
    await classifier.run([_book(1, 'こころ')]);
    expect(classifier.progress.value!.running, isFalse);
    expect(classifier.progress.value!.stopped, isTrue);
  });
}
