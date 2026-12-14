import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/status_change.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

Book _book(BookStatus status, List<Reading> readings, {String? tags}) => Book(
      id: 1,
      title: '本',
      author: '著者',
      status: status,
      readings: readings,
      tags: tags,
      rating: 40,
      currentPage: 120,
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  final now = DateTime(2026, 12, 14, 21, 30);
  final today = DateTime(2026, 12, 14);

  test('finishing finishes the reading in progress, wherever it is', () {
    final before = _book(BookStatus.inProgress, [
      Reading(startDate: DateTime(2020), finishDate: DateTime(2020, 2)),
      Reading(startDate: DateTime(2026, 12)),
    ]);
    final after = finishedBook(before, now, rating: 50);

    expect(after.status, BookStatus.read);
    expect(after.rating, 50);
    expect(after.currentPage, null);
    expect(after.readings[1].finishDate, today);
    expect(after.readings[0].finishDate, DateTime(2020, 2));
    // the book before is kept as it was, to undo
    expect(before.readings[1].finishDate, null);
    expect(before.status, BookStatus.inProgress);
  });

  test('finishing without a rating keeps the one there is', () {
    final after = finishedBook(_book(BookStatus.inProgress, []), now);
    expect(after.rating, 40);
    expect(after.readings.single.finishDate, today);
  });

  test('starting a book read before is a new reading', () {
    final before = _book(
        BookStatus.forLater,
        [
          Reading(startDate: DateTime(2020), finishDate: DateTime(2020, 2)),
        ],
        tags: wantTag);
    final after = startedBook(before, now);

    expect(after.status, BookStatus.inProgress);
    expect(after.readings, hasLength(2));
    expect(after.readings[0].startDate, DateTime(2020));
    expect(after.readings[1].startDate, today);
    expect(hasTag(after, wantTag), false);
    expect(after.currentPage, null);
  });

  test('a book read without a finish date keeps it when read again', () {
    final undated = startedBook(_book(BookStatus.read, []), now);
    expect(undated.readings, hasLength(2));
    expect(undated.readings[0].finishDate, DateTime(2026));
    expect(undated.readings[1].startDate, today);

    // only started: finished when it was added, or started if later
    final started = startedBook(
      _book(BookStatus.read, [Reading(startDate: DateTime(2026, 5, 2))]),
      now,
    );
    expect(started.readings[0].startDate, DateTime(2026, 5, 2));
    expect(started.readings[0].finishDate, DateTime(2026, 5, 2));
    expect(started.readings[1].startDate, today);
  });

  test('a book left goes on from its reading and page', () {
    final after = startedBook(
      _book(BookStatus.unfinished, [Reading(startDate: DateTime(2026, 3))]),
      now,
    );
    expect(after.readings.single.startDate, DateTime(2026, 3));
    expect(after.currentPage, 120);
  });

  test('undo puts back the status, and keeps what was changed since', () {
    final before = _book(BookStatus.forLater, [], tags: wantTag);
    final started = startedBook(before, now);
    final pinned = started.copyWith(pinned: true, hasCover: true);

    final undone = undoneStatusChange(pinned, before);
    expect(undone.status, BookStatus.forLater);
    expect(undone.readings, isEmpty);
    expect(undone.currentPage, 120);
    expect(hasTag(undone, wantTag), true);
    expect(undone.pinned, true);
    expect(undone.hasCover, true);
  });

  group('withStatus, several books at once', () {
    test('finished today, keeping the rating, without the ほしい tag', () {
      final reading = _book(
        BookStatus.inProgress,
        [Reading(startDate: DateTime(2026, 12, 1))],
      );
      final finished = withStatus(reading, StatusTarget.finished, now)!;
      expect(finished.status, BookStatus.read);
      expect(finished.rating, 40);
      expect(finished.readings.single.finishDate, today);
      expect(finished.dateModified, now);

      final wanted = _book(BookStatus.forLater, [], tags: wantTag);
      final read = withStatus(wanted, StatusTarget.finished, now)!;
      expect(hasTag(read, wantTag), false);
      expect(withStatus(read, StatusTarget.finished, now), isNull);
    });

    test('to read keeps what was read; a book read is not put back', () {
      final reading = _book(BookStatus.inProgress, [
        Reading(startDate: DateTime(2025, 1, 1), finishDate: DateTime(2025, 2)),
        Reading(startDate: DateTime(2026, 12, 1)),
      ]);
      final later = withStatus(reading, StatusTarget.toRead, now)!;
      expect(later.status, BookStatus.forLater);
      expect(later.readings.length, 2);
      expect(later.currentPage, 120);
      expect(withStatus(_book(BookStatus.read, []), StatusTarget.toRead, now),
          isNull);

      // a wanted book bought
      final wanted = _book(BookStatus.forLater, [], tags: '漫画|||||$wantTag');
      final bought = withStatus(wanted, StatusTarget.toRead, now)!;
      expect(hasTag(bought, wantTag), false);
      expect(hasTag(bought, '漫画'), true);
      expect(withStatus(bought, StatusTarget.toRead, now), isNull);
    });

    test('finished without a date, for books read long ago', () {
      final wanted = _book(BookStatus.forLater, [], tags: wantTag);
      final read = withStatus(wanted, StatusTarget.finishedUndated, now)!;
      expect(read.status, BookStatus.read);
      expect(read.readings, isEmpty);
      expect(read.currentPage, isNull);
      expect(hasTag(read, wantTag), false);
    });

    test('a start later than today is not after the finish', () {
      final early = _book(
        BookStatus.inProgress,
        [Reading(startDate: DateTime(2026, 12, 20))],
      );
      final finished = withStatus(early, StatusTarget.finished, now)!;
      expect(finished.readings.single.startDate, today);
      expect(finished.readings.single.finishDate, today);
    });

    test('undo puts back only what the change changed', () {
      final toRead = _book(BookStatus.forLater, []);
      final wanted = withStatus(toRead, StatusTarget.wanted, now)!;
      // rated and moved on meanwhile
      final edited = wanted.copyWith(rating: 50, currentPage: 30);
      final undone = undoneChange(edited, toRead, wanted);
      expect(hasTag(undone, wantTag), false);
      expect(undone.rating, 50);
      expect(undone.currentPage, 30);

      final reading = _book(
        BookStatus.inProgress,
        [Reading(startDate: DateTime(2026, 12, 1))],
      );
      final finished = withStatus(reading, StatusTarget.finished, now)!;
      final back =
          undoneChange(finished.copyWith(rating: 30), reading, finished);
      expect(back.status, BookStatus.inProgress);
      expect(back.readings.single.finishDate, isNull);
      expect(back.rating, 30);
    });

    test('only a book to read is wanted, only one being read is left', () {
      final toRead = _book(BookStatus.forLater, []);
      expect(
          hasTag(withStatus(toRead, StatusTarget.wanted, now)!, wantTag), true);
      expect(withStatus(_book(BookStatus.read, []), StatusTarget.wanted, now),
          isNull);

      final reading = _book(
        BookStatus.inProgress,
        [Reading(startDate: DateTime(2026, 12, 1))],
      );
      final left = withStatus(reading, StatusTarget.left, now)!;
      expect(left.status, BookStatus.unfinished);
      expect(left.currentPage, 120);
      expect(withStatus(toRead, StatusTarget.left, now), isNull);
    });

    test('started, and undone as it was', () {
      final toRead = _book(BookStatus.forLater, [], tags: wantTag);
      final started = withStatus(toRead, StatusTarget.reading, now)!;
      expect(started.status, BookStatus.inProgress);
      expect(started.readings.single.startDate, today);
      expect(hasTag(started, wantTag), false);
      expect(withStatus(started, StatusTarget.reading, now), isNull);

      final undone = undoneStatusChange(started, toRead);
      expect(undone.status, BookStatus.forLater);
      expect(undone.readings, isEmpty);
      expect(hasTag(undone, wantTag), true);
    });
  });
}
