import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Shelf extends Fake implements Repository {
  final books = <Book>[];
  int batches = 0;
  bool fail = false;
  @override
  Future<List<int>> insertBooks(List<Book> items) async {
    batches++;
    if (fail) throw StateError('failed insert');
    return [for (final book in items) await insertBook(book)];
  }

  @override
  Future<List<Book>> getDeletedBooks() async => [];

  @override
  Future<bool> undoSearchBatch(List<Book> saved) async {
    books.removeWhere((book) => saved.any((b) => b.id == book.id));
    return true;
  }

  @override
  Future<int> insertBook(Book book) async {
    books.add(book.copyWith(id: books.length + 1));
    return books.length;
  }

  @override
  Future<List<Book>> getBooks(int status) async =>
      books.where((b) => b.status.value == status).toList();

  @override
  Future<List<Book>> getAllNotDeletedBooks() async => books.toList();

  @override
  Future<bool> fillSearchDetails(Book saved, Book enriched) async {
    books[saved.id! - 1] = enriched.copyWith(id: saved.id);
    return true;
  }
}

void main() {
  test('consecutive batches share three workers and undo removes queued work',
      () async {
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final shelf = BookCubit(repository: _Shelf());
    addTearDown(shelf.close);
    await shelf.allBooks.first;
    final started = <int>[];
    final gate = Completer<Book?>();
    SearchAddition item(int id) => SearchAddition(
            Book.empty(status: BookStatus.read)
                .copyWith(title: '本$id', isbn: 'isbn$id'),
            [], () {
          started.add(id);
          return gate.future;
        });
    await shelf.addSearchBatch([item(1), item(2), item(3), item(4)]);
    final more = await shelf.addSearchBatch([item(5), item(6)]);
    expect(started, [1, 2, 3]);
    expect(await shelf.undoSearchBatch(more), isTrue);
    gate.complete(null);
    await Future<void>.delayed(Duration.zero);
    expect(started, [1, 2, 3, 4]);
  });
  test(
      'a batch skips shelf and selection duplicates and releases reservations after failure',
      () async {
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final repo = _Shelf();
    final shelf = BookCubit(repository: repo);
    addTearDown(shelf.close);
    await shelf.allBooks.first;
    SearchAddition volume(int n, String isbn) => SearchAddition(
        Book.empty(status: BookStatus.read)
            .copyWith(title: 'One piece 巻$n', author: '尾田栄一郎', isbn: isbn),
        [],
        null);
    final first = volume(1, '9784088725093');
    await shelf.addSearchBook(first.book, [], null);
    final items = [
      volume(4, '4-08-872509-3'),
      volume(2, '9784098501809'),
      volume(2, '9784098501816'),
      volume(3, '9784101010137')
    ];
    repo.fail = true;
    await expectLater(shelf.addSearchBatch(items), throwsStateError);
    repo.fail = false;
    final saved = await shelf.addSearchBatch(items);
    expect(saved.map((b) => b.id), [2, 3]);
    expect(saved.map((b) => b.isbn), ['9784098501809', '9784101010137']);
    expect(await shelf.addSearchBatch(items), isEmpty);
    expect(repo.batches, 2);
    expect(
        (await shelf.finishedBooks.firstWhere((b) => b.length == 3)).length, 3);
  });
  test(
      'consecutive read and pile adds refresh the right shelves before and after enrichment',
      () async {
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final shelf = BookCubit(repository: _Shelf());
    addTearDown(shelf.close);
    await shelf.allBooks.first;
    final read = Book.empty(status: BookStatus.read)
        .copyWith(title: '雪国', isbn: '9784101001012');
    final pile = Book.empty(status: BookStatus.forLater)
        .copyWith(title: 'こころ', isbn: '9784101010137');
    final details = Completer<Book?>();
    final saved = await shelf.addSearchBook(read, [], () => details.future);
    expect(saved, isNotNull);
    expect(await shelf.addSearchBook(read, [], null), isNull);
    expect(await shelf.addSearchBook(pile, [], null), isNotNull);
    final finished =
        await shelf.finishedBooks.firstWhere((books) => books.isNotEmpty);
    expect(finished.single.title, '雪国');
    expect(booksFinishedIn(finished, year: DateTime.now().year), isEmpty);
    expect(
        (await shelf.toReadBooks.firstWhere((books) => books.isNotEmpty))
            .single
            .title,
        'こころ');
    details.complete(read.copyWith(pages: 200));
    final enriched = await shelf.finishedBooks
        .firstWhere((books) => books.single.pages == 200);
    expect(enriched.single.readings, isEmpty);
    expect((await shelf.allBooks.first).length, 2);
  });
}
