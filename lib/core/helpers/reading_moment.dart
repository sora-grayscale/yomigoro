import 'dart:math';

import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';

DateTime _date(DateTime day) => DateTime.utc(day.year, day.month, day.day);

/// The pages read on [day], of all books
int pagesReadOn(Iterable<ReadingLogEntry> log, DateTime day) {
  final date = _date(day);
  var pages = 0;
  for (final entry in log) {
    if (_date(entry.day) == date) pages += entry.pages;
  }
  return pages;
}

/// The day [book] would be finished on at the pace of the last thirty
/// days, those without it too; null when that can't be told yet or is far
/// off. The first day only begins the count: its pages may have been read
/// long before they were recorded.
DateTime? expectedFinish(
    Book book, Iterable<ReadingLogEntry> log, DateTime today) {
  final left = (book.pages ?? 0) - (book.currentPage ?? 0);
  if ((book.pages ?? 0) <= 0 || left <= 0) return null;
  final now = _date(today);
  final days = <DateTime, int>{};
  for (final entry in log) {
    final day = _date(entry.day);
    final ago = now.difference(day).inDays;
    if (entry.bookId != book.id || entry.pages == 0) continue;
    if (ago >= 0 && ago < 30) days[day] = entry.pages;
  }
  if (days.length < 3) return null;
  final first = days.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  final pages = days.values.reduce((a, b) => a + b) - days[first]!;
  final needed = (left * now.difference(first).inDays / pages).ceil();
  if (needed > 60) return null;
  return DateTime(today.year, today.month, today.day + max(needed, 1));
}

/// Whether so many days read on are told of as more than another day
bool isStreakMilestone(int days) =>
    const {7, 30, 50}.contains(days) ||
    days > 0 && days % 100 == 0 ||
    days > 0 && days % 365 == 0;

/// How many times a book was finished in the year of [now], as the goal
/// counts them, and how many books ever by the author of [book]; [book]
/// itself, just finished, is among them
class FinishCount {
  FinishCount(Iterable<Book> shelf, Book book, DateTime now)
      : author = mainAuthor(book) {
    for (final each in [...shelf.where((e) => e.id != book.id), book]) {
      if (each.deleted) continue;
      final finishes = [
        for (final reading in each.readings)
          if (reading.finishDate != null) reading.finishDate!,
      ];
      year += finishes.where((e) => e.year == now.year).length;
      // one marked as read may have no dates
      if ((finishes.isNotEmpty || each.status == BookStatus.read) &&
          author != null &&
          mainAuthor(each)?.key == author!.key) byAuthor++;
    }
  }

  final Author? author;
  int year = 0;
  int byAuthor = 0;
}
