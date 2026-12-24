import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// What came of a book on a day: the pages read, begun or finished
class BookOnDay {
  BookOnDay(this.bookId, this.book);

  final int bookId;

  /// Null for one no more on the shelf
  final Book? book;

  /// The pages read, null when none were logged
  ReadingLogEntry? log;
  bool started = false;
  bool finished = false;

  /// Finished on this day the last time, so that its rating and review are
  /// of this day
  bool last = false;
}

/// The books of each day (2026-12-21): those finished first, then those
/// with the most pages read
Map<String, List<BookOnDay>> booksOnDays(
    Iterable<Book> shelf, Iterable<ReadingLogEntry> log) {
  final days = <String, Map<int, BookOnDay>>{};
  final books = {
    for (final book in shelf)
      if (book.id != null && !book.deleted) book.id!: book,
  };
  BookOnDay at(String day, int id) => days
      .putIfAbsent(day, () => {})
      .putIfAbsent(id, () => BookOnDay(id, books[id]));

  for (final entry in log) {
    at(ReadingLogEntry.dayKey(entry.day), entry.bookId).log = entry;
  }
  for (final book in books.values) {
    DateTime? last;
    for (final reading in book.readings) {
      final start = reading.startDate;
      final finish = reading.finishDate;
      if (start != null) {
        at(ReadingLogEntry.dayKey(start), book.id!).started = true;
      }
      if (finish != null) {
        at(ReadingLogEntry.dayKey(finish), book.id!).finished = true;
        if (last == null || finish.isAfter(last)) last = finish;
      }
    }
    if (last != null && book.status == BookStatus.read) {
      at(ReadingLogEntry.dayKey(last), book.id!).last = true;
    }
  }

  return {
    for (final day in days.entries)
      day.key: day.value.values.toList()
        ..sort((a, b) {
          if (a.finished != b.finished) return a.finished ? -1 : 1;
          final pages = (b.log?.pages ?? 0) - (a.log?.pages ?? 0);
          return pages != 0 ? pages : a.bookId - b.bookId;
        }),
  };
}
