import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/helpers/series_parser.dart';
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
    !book.deleted &&
    book.status == BookStatus.forLater &&
    !hasTag(book, wantTag);

DateTime? _lastFinished(Book book) {
  DateTime? last;
  for (final reading in book.readings) {
    final date = reading.finishDate;
    if (date != null && (last == null || date.isAfter(last))) last = date;
  }
  return last;
}

// Numeric volumes, 上・下 and 前編・後編 can share a title and author.
// Their ordering numbers alone do not identify the same edition.
String? _series(Book book) {
  final info = book.seriesInfo;
  if (info.seriesKey == null || info.volume == null) return null;
  return '${info.kind}:${info.seriesKey}';
}

class _SeriesProgress {
  final finished = <double>{};
  DateTime? lastRead;
  bool reading = false;
  bool hasMiddle = false;
  Book? firstUnread;

  void add(Book book, bool ownedUnread) {
    final volume = book.seriesInfo.volume!;
    if (book.status == BookStatus.inProgress) reading = true;
    // A middle part on the wish list or put aside still exists.
    if (volume == 2) hasMiddle = true;
    if (wasFinished(book)) {
      finished.add(volume);
      final date = _lastFinished(book) ?? DateTime(0);
      if (lastRead == null || date.isAfter(lastRead!)) lastRead = date;
    } else if (ownedUnread &&
        (firstUnread == null || volume < firstUnread!.seriesInfo.volume!)) {
      firstUnread = book;
    }
  }

  bool followsFinished(Book book) {
    final info = book.seriesInfo;
    final volume = info.volume!;
    // The parser assigns 3 to 下 and 後編 even for two-part works.
    final pair = (info.kind == VolumeKind.upperLower ||
            info.kind == VolumeKind.firstLast) &&
        volume == 3 &&
        !hasMiddle;
    return finished.contains(pair ? 1 : volume - 1);
  }

  bool canOffer(Book book) {
    if (reading || !identical(book, firstUnread)) return false;
    // Don't bring back a skipped volume as a short or long-waiting pick.
    return book.seriesInfo.volume! <= 1 || followsFinished(book);
  }
}

/// Up to three books, one per reason. When several series were finished
/// today, give the book on the finish sheet priority.
List<NextPick> nextToRead(List<Book> all,
    {required DateTime now, Book? justFinished}) {
  final toRead = <Book>[];
  final series = <String, _SeriesProgress>{};
  for (final book in all) {
    if (book.deleted) continue;
    final ownedUnread = isToRead(book);
    if (ownedUnread) toRead.add(book);
    final key = _series(book);
    if (key != null) {
      (series[key] ??= _SeriesProgress()).add(book, ownedUnread);
    }
  }
  if (toRead.isEmpty) return const [];

  bool offered(Book book) {
    final key = _series(book);
    return key == null || series[key]!.canOffer(book);
  }

  final picks = <NextPick>[];
  bool picked(Book book) => picks.any((p) => identical(p.book, book));

  final preferred = justFinished == null ? null : _series(justFinished);
  Book? continuation;
  DateTime? seriesRead;
  for (final entry in series.entries) {
    final progress = entry.value;
    final read = progress.lastRead;
    final book = progress.firstUnread;
    if (book == null ||
        read == null ||
        progress.reading ||
        !progress.followsFinished(book)) {
      continue;
    }
    if (entry.key == preferred) {
      continuation = book;
      break;
    }
    if (seriesRead == null || read.isAfter(seriesRead)) {
      continuation = book;
      seriesRead = read;
    }
  }
  if (continuation != null) {
    picks.add(NextPick(continuation, NextReason.continueSeries));
  }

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
  ], now: now, justFinished: book);
  return picks.isEmpty ? null : picks.first.book;
}
