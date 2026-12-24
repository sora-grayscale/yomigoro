import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// A day books were read on
class ReadingDay {
  ReadingDay(this.day);

  final DateTime day;
  int pages = 0;

  /// The books read, with their pages
  final books = <int, int>{};
}

/// The days of [log] books were read on, by day at midnight. A day with
/// no pages is a day still: e.g. a book finished whose pages were read on
/// days not known.
Map<DateTime, ReadingDay> readingDays(Iterable<ReadingLogEntry> log) {
  final days = <DateTime, ReadingDay>{};
  for (final entry in log) {
    final day = days.putIfAbsent(entry.day, () => ReadingDay(entry.day));
    day.pages += entry.pages;
    day.books[entry.bookId] = (day.books[entry.bookId] ?? 0) + entry.pages;
  }
  return days;
}

/// The days read on, as they are on a day. Days no more than three apart
/// belong together, so two days missed don't end a streak; the days
/// counted are only those read on.
class ReadingStreak {
  ReadingStreak(Iterable<DateTime> days, DateTime today)
      : today = _date(today) {
    // a day ahead, of a clock set wrong, is of no streak
    _read.addAll(days.map(_date).where((e) => !e.isAfter(this.today)));

    var run = 0;
    DateTime? previous;
    for (final day in _read.toList()..sort()) {
      run = previous != null && _joined(previous, day) ? run + 1 : 1;
      if (run > longest) longest = run;
      previous = day;
    }
    // it goes on while a day read now would still belong to it
    if (previous != null && _joined(previous, this.today)) this.days = run;
    last = previous;
  }

  // the calendar day in UTC, where every day has 24 hours
  static DateTime _date(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day);

  static bool _joined(DateTime day, DateTime next) =>
      next.difference(day).inDays <= 3;

  final _read = <DateTime>{};

  /// In UTC, as are the days asked of [read]
  final DateTime today;

  /// Read on in the streak of today, 0 when there is none
  int days = 0;

  /// The most there were in a streak
  int longest = 0;

  /// The last day read on, in UTC
  DateTime? last;

  bool read(DateTime day) => _read.contains(_date(day));

  bool get readToday => _read.contains(today);

  /// The days read on of the last thirty
  int get lately => _read.where((e) => today.difference(e).inDays < 30).length;
}

/// The book read on [day] as far as its dates tell, the one begun last;
/// null when none was
Book? bookReadOn(Iterable<Book> books, DateTime day) {
  final date = DateTime(day.year, day.month, day.day);
  Book? found;
  DateTime? begun;
  void take(Book book, DateTime start) {
    if (start.isAfter(day) &&
        ReadingLogEntry.dayKey(start) != ReadingLogEntry.dayKey(day)) return;
    if (begun == null || start.isAfter(begun!)) {
      found = book;
      begun = start;
    }
  }

  for (final book in books) {
    if (book.deleted || book.id == null) continue;
    final now = book.status == BookStatus.inProgress;
    var dated = false;
    for (final reading in book.readings) {
      final start = reading.startDate;
      final finish = reading.finishDate;
      if (start == null) continue;
      dated = true;
      if (finish == null ? now : !finish.isBefore(date)) take(book, start);
    }
    if (now && !dated) take(book, book.dateAdded);
  }
  return found;
}

/// The days and pages of a month
class MonthReading {
  const MonthReading(this.days, this.pages);

  final int days;
  final int pages;
}

MonthReading monthReading(Map<DateTime, ReadingDay> days, int year, int month) {
  var count = 0;
  var pages = 0;
  for (final day in days.values) {
    if (day.day.year != year || day.day.month != month) continue;
    count++;
    pages += day.pages;
  }
  return MonthReading(count, pages);
}

/// The books finished on each day (2026-12-21), once a day each: from the
/// readings, as books from before the log or imported ones aren't in it
Map<String, List<Book>> booksFinishedByDay(Iterable<Book> books) {
  final days = <String, List<Book>>{};
  for (final book in books) {
    for (final reading in book.readings) {
      final date = reading.finishDate;
      if (date == null) continue;
      final day = days.putIfAbsent(ReadingLogEntry.dayKey(date), () => []);
      if (!day.contains(book)) day.add(book);
    }
  }
  return days;
}
