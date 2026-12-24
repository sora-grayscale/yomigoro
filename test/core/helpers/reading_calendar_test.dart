import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_log_entry.dart';

ReadingLogEntry _entry(int book, DateTime day, int from, int to) =>
    ReadingLogEntry(bookId: book, day: day, fromPage: from, toPage: to);

void main() {
  test('pages a day, of all the books read that day', () {
    final days = readingDays([
      _entry(1, DateTime(2026, 12, 1), 0, 30),
      _entry(2, DateTime(2026, 12, 1), 100, 120),
      // moved back for a re-read: no pages
      _entry(3, DateTime(2026, 12, 2), 200, 0),
    ]);
    expect(days[DateTime(2026, 12, 1)]!.pages, 50);
    expect(days[DateTime(2026, 12, 1)]!.books, {1: 30, 2: 20});
    expect(days[DateTime(2026, 12, 2)]!.pages, 0);
    expect(monthReading(days, 2026, 12).days, 2);
    expect(monthReading(days, 2026, 12).pages, 50);
    expect(monthReading(days, 2026, 11).days, 0);
  });

  test('a streak goes on over two days missed, and counts the days read', () {
    final days = [
      DateTime(2026, 11, 20),
      DateTime(2026, 11, 29, 23),
      DateTime(2026, 11, 30),
      DateTime(2026, 12, 3),
      // twice on a day, and one of a clock set wrong
      DateTime(2026, 12, 3, 9),
      DateTime(2027, 1, 1),
      DateTime(2027, 1, 2),
      DateTime(2027, 1, 3),
      DateTime(2027, 1, 4),
    ];
    ReadingStreak on(int day) =>
        ReadingStreak(days, DateTime(2026, 12, day, 8));
    expect([for (var i = 1; i < 9; i++) on(i).days], [2, 2, 3, 3, 3, 3, 0, 0]);
    expect([on(3).readToday, on(4).readToday], [true, false]);
    expect(on(8).longest, 3);
    // the first day was a month before
    expect([on(3).lately, on(19).lately, on(20).lately], [4, 4, 3]);
    final none = ReadingStreak(const [], DateTime(2026));
    expect([none.days, none.longest, none.lately], [0, 0, 0]);
  });

  test('the book a day is told of is one read then', () {
    Book book(int id, BookStatus status, DateTime? start, [DateTime? finish]) =>
        Book(
          id: id,
          title: '$id',
          author: '',
          status: status,
          readings: [Reading(startDate: start, finishDate: finish)],
          dateAdded: DateTime(2026, 12, 10),
          dateModified: DateTime(2026, 12, 10),
        );
    final books = [
      book(1, BookStatus.read, DateTime(2026, 11, 1), DateTime(2026, 11, 20)),
      book(2, BookStatus.inProgress, DateTime(2026, 11, 10)),
      book(3, BookStatus.inProgress, null),
      book(4, BookStatus.unfinished, DateTime(2026, 12, 1)),
    ];
    int? on(int month, int day) =>
        bookReadOn(books, DateTime(2026, month, day))?.id;
    expect(
        [on(10, 1), on(11, 1), on(11, 15), on(11, 20), on(12, 5), on(12, 10)],
        [null, 1, 2, 2, 2, 3]);
  });

  test('days are written and read back', () {
    final entry = _entry(7, DateTime(2026, 3, 4), 1, 9);
    final read = ReadingLogEntry.fromJSON(entry.toJSON())!;
    expect(read.day, DateTime(2026, 3, 4));
    expect(read.toJSON(), entry.toJSON());
    expect(ReadingLogEntry.fromJSON({'book_id': 'x'}), null);
    expect(ReadingLogEntry.parseDay('2026-02-31'), null);
    expect(ReadingLogEntry.parseDay(20260201), null);
    expect(ReadingLogEntry.parseDay('2026-02-28'), DateTime(2026, 2, 28));
  });
}
