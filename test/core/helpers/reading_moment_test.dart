import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_moment.dart';
import 'package:openreads/core/helpers/reading_timeline.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_log_entry.dart';

final _today = DateTime(2026, 12, 24, 21);

Book _book(int id,
        {String author = '夏目 漱石',
        int? page,
        BookStatus status = BookStatus.read,
        List<Reading> readings = const []}) =>
    Book(
      id: id,
      title: '本$id',
      author: author,
      status: status,
      readings: readings,
      pages: 300,
      currentPage: page,
      dateAdded: DateTime(2020),
      dateModified: DateTime(2020),
    );

ReadingLogEntry _log(int book, int ago, int from, int to) => ReadingLogEntry(
    bookId: book,
    day: DateTime(2026, 12, 24 - ago),
    fromPage: from,
    toPage: to);

void main() {
  test('the pages of a day are of all books', () {
    final log = [_log(1, 0, 10, 30), _log(2, 0, 50, 40), _log(2, 1, 0, 9)];
    expect(pagesReadOn(log, _today), 20);
    expect(pagesReadOn(log, DateTime.utc(2026, 12, 23)), 9);
  });

  group('the day of finishing', () {
    // 40 pages in the 4 days since the first
    final log = [
      _log(1, 4, 0, 160),
      _log(1, 2, 160, 180),
      _log(1, 0, 180, 200)
    ];

    test('is by the pace since the first day, days missed too', () {
      expect(expectedFinish(_book(1, page: 200), log, _today),
          DateTime(2027, 1, 3));
    });

    test('is not told too early, too far off, or without pages', () {
      expect(expectedFinish(_book(1, page: 200), log.skip(1), _today), isNull);
      expect(expectedFinish(_book(2, page: 200), log, _today), isNull);
      expect(expectedFinish(_book(1, page: 300), log, _today), isNull);
      final slow = [_log(1, 20, 0, 5), _log(1, 9, 5, 6), _log(1, 0, 6, 7)];
      expect(expectedFinish(_book(1, page: 7), slow, _today), isNull);
      // a month ago is no pace of now
      final old = [for (final e in log) _log(1, 31 + e.day.day, 0, 50)];
      expect(expectedFinish(_book(1, page: 200), old, _today), isNull);
    });
  });

  test('a book finished is counted in the year and of its author', () {
    final read = Reading(finishDate: DateTime(2026, 3));
    final before = Reading(finishDate: DateTime(2025, 3));
    final now = _book(9, readings: [Reading(finishDate: _today)]);
    final count = FinishCount([
      _book(1, readings: [read, before]),
      _book(2, author: '夏目漱石', readings: [before]),
      _book(3, author: '村上 春樹', readings: [read]),
      // read, by dates not known
      _book(4),
      // as it was before
      _book(9, status: BookStatus.inProgress),
    ], now, _today);
    expect(count.year, 3);
    expect(count.byAuthor, 4);
    expect(count.author!.name, '夏目 漱石');
    expect(FinishCount(const [], _book(1, author: ''), _today).byAuthor, 0);
  });

  test('milestones', () {
    expect([
      for (var i = 0; i <= 400; i++)
        if (isStreakMilestone(i)) i
    ], [
      7,
      30,
      50,
      100,
      200,
      300,
      365,
      400
    ]);
  });

  test('the books of a day: what was finished first, then by pages', () {
    final days = booksOnDays([
      _book(1, readings: [
        Reading(startDate: DateTime(2026, 12, 20), finishDate: _today),
        Reading(finishDate: DateTime(2020, 1, 2)),
      ]),
      _book(2, status: BookStatus.inProgress),
    ], [
      _log(2, 0, 0, 80),
      _log(1, 0, 90, 100),
      _log(7, 0, 0, 90),
    ]);
    expect(days.keys, containsAll(['2026-12-24', '2026-12-20', '2020-01-02']));
    final today = days['2026-12-24']!;
    expect(today.map((e) => e.bookId), [1, 7, 2]);
    expect(today.first.last, isTrue);
    expect(today[1].book, isNull);
    expect(days['2026-12-20']!.single.started, isTrue);
    // the review isn't of the first time
    expect(days['2020-01-02']!.single.finished, isTrue);
    expect(days['2020-01-02']!.single.last, isFalse);
  });
}
