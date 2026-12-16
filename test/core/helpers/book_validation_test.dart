import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/book_validation.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

void main() {
  test('a Web book without an author can be corrected after restore', () {
    final book = Book.empty()..title = 'ある本';
    expect(validateBook(book, originallyAnonymous: true), isNull);
    expect(validateBook(book, originallyAnonymous: false),
        BookIssue.missingAuthor);
    book.title = '　';
    expect(
        validateBook(book, originallyAnonymous: true), BookIssue.missingTitle);
  });

  test('correcting a total cannot hide existing progress', () {
    final book = Book.empty()
      ..title = 'ある本'
      ..author = '作者'
      ..currentPage = 55;
    for (final total in [null, 55, 80, 54, 0]) {
      book.pages = total;
      expect(validateBook(book, originallyAnonymous: false),
          total != null && total < 55 ? BookIssue.shortTotal : null);
      expect(book.currentPage, 55);
    }
    book.pages = null;
    book.readings = [
      Reading(startDate: DateTime(2026, 2), finishDate: DateTime(2026, 1))
    ];
    expect(validateBook(book, originallyAnonymous: false),
        BookIssue.datesReversed);
  });
}
