import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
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

  test('a streak goes on until today, or yesterday when today is not read yet',
      () {
    final days = [
      DateTime(2026, 11, 29),
      DateTime(2026, 11, 30),
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 3),
    ];
    expect(readingStreak(days, DateTime(2026, 12, 1, 22)), 3);
    expect(readingStreak(days, DateTime(2026, 12, 2, 8)), 3);
    expect(readingStreak(days, DateTime(2026, 12, 3, 8)), 1);
    expect(readingStreak(days, DateTime(2026, 12, 5)), 0);
    expect(longestStreak(days), 3);
    expect(longestStreak(const []), 0);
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
