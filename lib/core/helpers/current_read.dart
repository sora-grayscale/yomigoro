import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// Pick a volume, not an aggregate series card. Daily logs have no clock
/// time, so prefer the most recent page entry of this session on a tie.
Book? currentRead(Iterable<Book> books, Iterable<ReadingLogEntry> log,
    {int? lastPageBookId}) {
  final reading = {
    for (final book in books)
      if (!book.deleted &&
          book.id != null &&
          book.status == BookStatus.inProgress)
        book.id!: book,
  };
  if (reading.isEmpty) return null;
  if (reading.length == 1) return reading.values.single;

  int day(DateTime date) => date.year * 10000 + date.month * 100 + date.day;
  final activity = <int, int>{};
  for (final entry in log) {
    if (!reading.containsKey(entry.bookId)) continue;
    final date = day(entry.day);
    if (date > (activity[entry.bookId] ?? 0)) activity[entry.bookId] = date;
  }

  int score(Book book) {
    final start = getLatestStartDate(book);
    final recorded = activity[book.id];
    if (recorded == null) return day(start ?? book.dateAdded);
    return start != null && day(start) > recorded ? day(start) : recorded;
  }

  final scores = {for (final book in reading.values) book.id!: score(book)};
  return reading.values.reduce((a, b) {
    final first = scores[a.id]!;
    final second = scores[b.id]!;
    if (first != second) return first > second ? a : b;
    if (a.id == lastPageBookId) return a;
    if (b.id == lastPageBookId) return b;
    if (a.pinned != b.pinned) return a.pinned ? a : b;
    final modified = a.dateModified.compareTo(b.dateModified);
    if (modified != 0) return modified > 0 ? a : b;
    return a.id! > b.id! ? a : b;
  });
}
