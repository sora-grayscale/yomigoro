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
