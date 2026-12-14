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
    // a start set later than today (e.g. imported) isn't after the finish
    final start = open.startDate;
    if (start != null && start.isAfter(_day(now))) open.startDate = _day(now);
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

/// What books are changed to, several at once. [finishedUndated] is
/// read some time, e.g. long ago, without a date put in the statistics.
enum StatusTarget { reading, finished, finishedUndated, toRead, wanted, left }

bool _sameReadings(List<Reading> a, List<Reading> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].startDate != b[i].startDate ||
        a[i].finishDate != b[i].finishDate ||
        a[i].customReadingTime?.milliSeconds !=
            b[i].customReadingTime?.milliSeconds) {
      return false;
    }
  }
  return true;
}

/// [now] with only what changed from [before] to [changed] put back: what
/// was edited meanwhile on what the change didn't touch is kept
Book undoneChange(Book now, Book before, Book changed) {
  final undone = now.copyWith();
  if (changed.status != before.status) undone.status = before.status;
  if (!_sameReadings(changed.readings, before.readings)) {
    undone.readings = _copyOf(before.readings);
  }
  if (changed.rating != before.rating) undone.rating = before.rating;
  if (changed.currentPage != before.currentPage) {
    undone.currentPage = before.currentPage;
  }
  if (hasTag(changed, wantTag) != hasTag(before, wantTag)) {
    undone.tags = tagsWith(undone, wantTag, added: hasTag(before, wantTag));
  }
  return undone;
}

/// [book] changed to [target] on [now], or null when it's already that or
/// can't be: a book read isn't put back to read (積読), only a book being
/// read is left (中断), and only one not read yet is wanted (ほしい).
/// Nothing read is lost: readings and the page stay.
Book? withStatus(Book book, StatusTarget target, DateTime now) {
  final wanted = book.status == BookStatus.forLater && hasTag(book, wantTag);
  final Book changed;
  switch (target) {
    case StatusTarget.reading:
      if (book.status == BookStatus.inProgress) return null;
      changed = startedBook(book, now);
      break;
    case StatusTarget.finished:
      if (book.status == BookStatus.read) return null;
      // finished without a page log, as the book screen would: the pages
      // weren't read today
      changed = finishedBook(book, now);
      break;
    case StatusTarget.finishedUndated:
      if (book.status == BookStatus.read) return null;
      changed = withoutWantIfNotForLater(
        book.copyWith(status: BookStatus.read),
      );
      changed.currentPage = null;
      break;
    case StatusTarget.toRead:
      if (book.status == BookStatus.read ||
          (book.status == BookStatus.forLater && !wanted)) {
        return null;
      }
      changed = book.copyWith(status: BookStatus.forLater);
      changed.tags = tagsWith(book, wantTag, added: false);
      break;
    case StatusTarget.wanted:
      if (wanted || book.status != BookStatus.forLater) return null;
      changed = book.copyWith();
      changed.tags = tagsWith(book, wantTag, added: true);
      break;
    case StatusTarget.left:
      if (book.status != BookStatus.inProgress) return null;
      changed = book.copyWith(status: BookStatus.unfinished);
      break;
  }
  return changed.copyWith(dateModified: now);
}
