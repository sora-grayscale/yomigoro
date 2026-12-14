import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

// the readings are copied, the book before the change is kept for undo
List<Reading> _copyOf(List<Reading> readings) => [
      for (final r in readings)
        Reading(
          startDate: r.startDate,
          finishDate: r.finishDate,
          customReadingTime: r.customReadingTime,
        ),
    ];

// the reading not finished, wherever it is: books from the database have
// it first, ones edited here can have it last
Reading? _openReading(List<Reading> readings) {
  for (final r in readings) {
    if (r.finishDate == null) return r;
  }
  return null;
}

DateTime _day(DateTime now) => DateTime(now.year, now.month, now.day);

/// The book finished on [now], with [rating] when one was given. The
/// reading in progress is finished; a book read before is read again.
Book finishedBook(Book book, DateTime now, {int? rating}) {
  final readings = _copyOf(book.readings);
  final open = _openReading(readings);
  if (open != null) {
    open.finishDate = _day(now);
  } else {
    readings.add(Reading(finishDate: _day(now)));
  }

  final finished = book.copyWith(
    status: BookStatus.read,
    rating: rating,
    readings: readings,
  );
  // a re-read starts from the beginning
  finished.currentPage = null;
  return withoutWantIfNotForLater(finished);
}

/// [now] with what a status change changed put back as in [before]: the
/// status, its dates, rating, page and the ほしい tag
Book undoneStatusChange(Book now, Book before) {
  final undone = now.copyWith(
    status: before.status,
    readings: _copyOf(before.readings),
  );
  undone.rating = before.rating;
  undone.currentPage = before.currentPage;
  // only ほしい: other tags may have been changed since
  undone.tags = tagsWith(undone, wantTag, added: hasTag(before, wantTag));
  return undone;
}

// a book read without a finish date, before it's read again: the time it
// was read would be lost, as it's no longer finished. It's taken to have
// been finished when it was added (or started, if that's later).
void _finishUndated(Book book, List<Reading> readings) {
  final added = _day(book.dateAdded);
  if (readings.isEmpty) {
    readings.add(Reading(finishDate: added));
    return;
  }
  for (final r in readings) {
    if (r.finishDate != null) continue;
    final start = r.startDate;
    r.finishDate = start != null && start.isAfter(added) ? start : added;
  }
}

/// The book started on [now]. A reading that was left (中断) goes on from
/// where it was; after a finished one, the book is read again.
Book startedBook(Book book, DateTime now) {
  final readings = _copyOf(book.readings);
  if (book.status == BookStatus.read) _finishUndated(book, readings);
  final open = _openReading(readings);
  if (open != null) {
    open.startDate ??= _day(now);
  } else {
    readings.add(Reading(startDate: _day(now)));
  }

  final started = book.copyWith(
    status: BookStatus.inProgress,
    readings: readings,
  );
  // the page of a book left is kept, a new reading starts from the start
  if (book.status != BookStatus.unfinished) started.currentPage = null;
  return withoutWantIfNotForLater(started);
}
