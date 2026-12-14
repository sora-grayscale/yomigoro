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
}
