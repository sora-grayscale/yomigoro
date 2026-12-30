import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/database/database_controler.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/model/reading_log_entry.dart';

import 'package:openreads/core/constants/enums/enums.dart';

class Repository {
  final DatabaseController dbController = DatabaseController();

  Future<List<Book>> getAllNotDeletedBooks() =>
      dbController.getAllNotDeletedBooks();

  Future<List<Book>> getAllBooks() => dbController.getAllBooks();

  Future<List<Book>> getBooks(int status) => dbController.getBooks(
        status: status,
      );

  Future<List<Book>> searchBooks(String query) => dbController.searchBooks(
        query: query,
      );

  Future<int> countBooks(int status) => dbController.countBooks(status: status);

  Future<int> insertBook(Book book) => dbController.createBook(book);

  Future<bool> fillSearchDetails(Book saved, Book enriched) =>
      dbController.fillSearchDetails(saved, enriched);

  Future<bool> undoSearchBatch(List<Book> saved) =>
      dbController.undoSearchBatch(saved);

  Future<bool> undoSearchAdd(Book saved) => dbController.undoSearchAdd(saved);

  Future updateBook(Book book) => dbController.updateBook(book);

  Future<void> updateSeries(List<Book> books, {required bool alignAuthors}) =>
      dbController.updateSeries(books, alignAuthors: alignAuthors);

  Future<List<Book>> updateCategories(
          List<int> ids, BookCategory? category, DateTime now) =>
      dbController.updateCategories(ids, category, now);

  Future<void> setClassifications(List<Book> books) =>
      dbController.setClassifications(books);

  Future<void> updateStatuses(List<Book> books) =>
      dbController.updateStatuses(books);

  Future updateRating(int id, int? rating) =>
      dbController.updateRating(id, rating);

  Future updateCover(int id, bool hasCover, String? blurHash) =>
      dbController.updateCover(id, hasCover, blurHash);

  Future<void> setDeleted(Set<int> ids, bool deleted) =>
      dbController.setDeleted(ids, deleted);

  Future<void> updateMetadata(
          Set<int> ids, BulkEditOption field, String value) =>
      dbController.updateMetadata(ids, field, value);

  Future<List<Map<String, Object?>>> getBulkFields(Set<int> ids) =>
      dbController.getBulkFields(ids);

  Future<void> restoreBulkFields(List<Map<String, Object?>> before,
          List<Map<String, Object?>> after) =>
      dbController.restoreBulkFields(before, after);

  Future deleteBook(int index) => dbController.deleteBook(index);

  Future<Book?> getBook(int index) => dbController.getBook(index);

  Future<List<Book>> getDeletedBooks() => dbController.getDeletedBooks();

  Future<int> removeAllBooks() => dbController.removeAllBooks();

  Future<List<int>> replaceAllBooks(
    List<Book> books, {
    List<ReadingLogEntry> log = const [],
    List<BookMemo> memos = const [],
    DiaryFile? diary,
  }) =>
      dbController.replaceAllBooks(books, log: log, memos: memos, diary: diary);

  Future<List<BookMemo>> getMemos() => dbController.getMemos();

  Future<int> saveMemo(BookMemo memo) => dbController.saveMemo(memo);

  Future<void> deleteMemo(int id) => dbController.deleteMemo(id);

  Future<void> savePage(int bookId, int page, DateTime day) =>
      dbController.savePage(bookId, page, day);

  Future<ReadingLogEntry?> logFinished(int bookId, int pages, DateTime day) =>
      dbController.logFinished(bookId, pages, day);

  Future<void> restoreLogRow(
    int bookId,
    DateTime day,
    ReadingLogEntry? entry,
  ) =>
      dbController.restoreLogRow(bookId, day, entry);

  Future<List<ReadingLogEntry>> getReadingLog() => dbController.getReadingLog();

  Future<List<int>> insertBooks(List<Book> books) =>
      dbController.createBooks(books);

  Future<List<Object?>> deleteBooks(Set<int> ids) =>
      dbController.deleteBooks(ids);

  Future<int> getDatabaseVersion() => dbController.getDatabaseVersion();
}
