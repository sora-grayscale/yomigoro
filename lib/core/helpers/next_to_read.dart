import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/helpers/status_change.dart';
import 'package:openreads/model/book.dart';

// What to read next from the books not read yet (積読): the next volume of
// a series being read, the book that has waited the longest, and the
// shortest one, for when there's little time.

enum NextReason { continueSeries, waitingLong, short }

class NextPick {
  const NextPick(this.book, this.reason);

  final Book book;
  final NextReason reason;
}

/// Books waiting this long are worth a nudge
const waitingFor = Duration(days: 90);

/// The books owned and not read yet: 積読 without ほしい
bool isToRead(Book book) =>
    book.status == BookStatus.forLater && !hasTag(book, wantTag);

DateTime? _lastFinished(Book book) {
  DateTime? last;
  for (final reading in book.readings) {
    final date = reading.finishDate;
    if (date != null && (last == null || date.isAfter(last))) last = date;
  }
  return last;
}

/// Up to three books of [all] to read next, each for one reason, each
/// book once
List<NextPick> nextToRead(List<Book> all, {required DateTime now}) {
  final toRead = all.where(isToRead).toList();
  if (toRead.isEmpty) return const [];

  // the series being read, the volumes read, and when
  final lastRead = <String, DateTime>{};
  final finishedVolumes = <String, Set<double>>{};
  final reading = <String>{};
  for (final book in all) {
    final key = book.seriesInfo.seriesKey;
    final volume = book.seriesInfo.volume;
    if (key == null || volume == null) continue;
    if (book.status == BookStatus.inProgress) reading.add(key);
    if (!wasFinished(book)) continue;
    // a volume finished without a date counts, after all the dated ones
    final date = _lastFinished(book) ?? DateTime(0);
    final last = lastRead[key];
    if (last == null || date.isAfter(last)) lastRead[key] = date;
    (finishedVolumes[key] ??= <double>{}).add(volume);
  }

  // of a series, only the first volume not read yet is offered (one read
  // before and put back isn't it), and none of a series being read
  final firstUnread = <String, Book>{};
  for (final book in toRead) {
    if (wasFinished(book)) continue;
    final key = book.seriesInfo.seriesKey;
    final volume = book.seriesInfo.volume;
    if (key == null || volume == null) continue;
    final other = firstUnread[key];
    if (other == null || volume < other.seriesInfo.volume!) {
      firstUnread[key] = book;
    }
  }
  bool offered(Book book) {
    final key = book.seriesInfo.seriesKey;
    if (key == null || book.seriesInfo.volume == null) return true;
    if (reading.contains(key)) return false;
    return identical(firstUnread[key], book);
  }

  final picks = <NextPick>[];
  bool picked(Book book) => picks.any((p) => identical(p.book, book));

  // 1. the next volume of the series read last
  Book? series;
  DateTime? seriesRead;
  for (final entry in firstUnread.entries) {
    final key = entry.key;
    final read = lastRead[key];
    if (read == null || reading.contains(key)) continue;
    // the volume right after one read: not 12 after reading 1 only, nor
    // 3 when 2 is wanted or left
    final volume = entry.value.seriesInfo.volume!;
    if (!finishedVolumes[key]!.contains(volume - 1)) continue;
    if (seriesRead == null || read.isAfter(seriesRead)) {
      series = entry.value;
      seriesRead = read;
    }
  }
  if (series != null) picks.add(NextPick(series, NextReason.continueSeries));

  final rest = toRead.where((e) => offered(e) && !picked(e)).toList();

  // 2. the one added the longest ago, if it has waited a while
  if (rest.isNotEmpty) {
    final oldest =
        rest.reduce((a, b) => b.dateAdded.isBefore(a.dateAdded) ? b : a);
    if (now.difference(oldest.dateAdded) >= waitingFor) {
      picks.add(NextPick(oldest, NextReason.waitingLong));
    }
  }

  // 3. the shortest one with a page count
  final withPages =
      rest.where((e) => (e.pages ?? 0) > 0 && !picked(e)).toList();
  if (withPages.isNotEmpty) {
    final shortest = withPages.reduce((a, b) => b.pages! < a.pages! ? b : a);
    picks.add(NextPick(shortest, NextReason.short));
  }

  return picks;
}

/// The whole months [book] has waited since it was added
int monthsWaited(Book book, DateTime now) {
  final added = book.dateAdded;
  var months = (now.year - added.year) * 12 + now.month - added.month;
  // from the 31st to the 30th, the last day, is a whole month
  final lastDay = DateTime(now.year, now.month + 1, 0).day;
  if (now.day < added.day && now.day != lastDay) months--;
  return months < 0 ? 0 : months;
}

/// Preview a finish without changing the saved book or the reading log.
Book? nextAfterFinish(Book book, List<Book> shelf, {required DateTime now}) {
  if (book.id == null || shelf.isEmpty) return null;
  final picks = nextToRead([
    finishedBook(book, now),
    for (final other in shelf)
      if (!other.deleted && other.id != null && other.id != book.id) other,
  ], now: now);
  return picks.isEmpty ? null : picks.first.book;
}
