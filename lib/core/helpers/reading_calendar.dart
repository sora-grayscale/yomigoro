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

DateTime _midnight(DateTime time) => DateTime(time.year, time.month, time.day);

/// The days in a row books were read on until [today]; a day not read on
/// yet today doesn't break it, it's still yesterday's
int readingStreak(Iterable<DateTime> days, DateTime today) {
  final read = days.map(_midnight).toSet();
  var day = _midnight(today);
  if (!read.contains(day)) day = DateTime(day.year, day.month, day.day - 1);

  var streak = 0;
  while (read.contains(day)) {
    streak++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return streak;
}

/// The most days in a row books were read on
int longestStreak(Iterable<DateTime> days) {
  final sorted = days.map(_midnight).toSet().toList()..sort();
  var longest = 0;
  var current = 0;
  DateTime? previous;
  for (final day in sorted) {
    final next = previous == null
        ? null
        : DateTime(previous.year, previous.month, previous.day + 1);
    current = day == next ? current + 1 : 1;
    if (current > longest) longest = current;
    previous = day;
  }
  return longest;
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
