import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/model/book.dart';

/// Two or more books with the same series key, by volume
class SeriesGroup {
  SeriesGroup(this.key, List<Book> books) : books = [...books]..sort(_byVolume);

  final String key;
  final List<Book> books;

  // the name set by hand, as the titles can be written differently
  String get title {
    for (final book in books.reversed) {
      final name = book.seriesName;
      if (name != null) return name;
    }
    return books.last.seriesInfo.baseTitle;
  }

  // the cover of the newest volume is shown for the series
  Book get latest => books.last;

  // the volume to read next, in a list of books not read yet. Books without
  // a volume (e.g. named into the series by hand) come first by volume,
  // but aren't the next volume.
  Book get first => books.firstWhere(
        (e) => e.seriesInfo.volume != null,
        orElse: () => books.first,
      );
}

// books without a volume, e.g. named by hand, in the order they were added
int _byVolume(Book a, Book b) {
  final byVolume =
      (a.seriesInfo.volume ?? 0).compareTo(b.seriesInfo.volume ?? 0);
  if (byVolume != 0) return byVolume;

  final byDate = a.dateAdded.compareTo(b.dateAdded);
  return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
}

/// Series of two or more books, by series key
Map<String, SeriesGroup> findSeries(Iterable<Book> books) {
  final byKey = <String, List<Book>>{};
  for (final book in books) {
    final key = book.seriesInfo.seriesKey;
    if (key == null) continue;
    byKey.putIfAbsent(key, () => []).add(book);
  }

  return {
    for (final entry in byKey.entries)
      if (entry.value.length > 1)
        entry.key: SeriesGroup(entry.key, entry.value),
  };
}

/// Replaces the books of each series with one book where the first of them
/// was in the sorted list. [groupsByBookId] gets the series of that book.
/// The book is the newest volume, or the first one with [firstVolume],
/// e.g. the next one to read in the books to read.
List<Book> groupSeries(
  List<Book> sorted,
  Map<int, SeriesGroup> groupsByBookId, {
  bool firstVolume = false,
}) {
  final series = findSeries(sorted);
  final shown = <String>{};
  final result = <Book>[];

  for (final book in sorted) {
    final group = series[book.seriesInfo.seriesKey];
    if (group == null) {
      result.add(book);
      continue;
    }
    if (!shown.add(group.key)) continue;

    final shownBook = firstVolume ? group.first : group.latest;
    if (shownBook.id != null) groupsByBookId[shownBook.id!] = group;
    result.add(shownBook);
  }

  return result;
}

/// Puts the books of each author together, keeping the sorted order within
/// an author. Authors are in the order of their names.
List<Book> groupByAuthor(List<Book> sorted, {required bool isAsc}) {
  final byAuthor = <String, List<Book>>{};
  for (final book in sorted) {
    byAuthor.putIfAbsent(_authorKey(book), () => []).add(book);
  }

  // by the reading of Japanese names (五十音順)
  final sortKeys = authorSortKeys(sorted);
  String sortKey(String author) => sortKeys[byAuthor[author]!.first]!;
  final authors = byAuthor.keys.toList()
    ..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
  return [
    for (final author in isAsc ? authors : authors.reversed)
      ...byAuthor[author]!,
  ];
}

/// Whether the book starts a new author in a list made by [groupByAuthor]
bool startsNewAuthor(List<Book> books, int index) =>
    index == 0 || _authorKey(books[index - 1]) != _authorKey(books[index]);

String _authorKey(Book book) => normalizeForSearch(book.author);

/// What has been read of a series and what's missing,
/// from all the books of the series (of any status)
class SeriesProgress {
  SeriesProgress(List<Book> seriesBooks) {
    // wanted books aren't owned yet
    final allBooks = seriesBooks.where((e) => !hasTag(e, wantTag)).toList();
    completed = seriesBooks.any((e) => hasTag(e, completedTag));

    // 上・下 aren't numbers to count
    final books =
        allBooks.where((e) => e.seriesInfo.kind == VolumeKind.number).toList();
    final numbered =
        books.map((e) => e.seriesInfo.volume).whereType<double>().toSet();

    // a volume read again was read
    final read = books
        .where(wasFinished)
        .map((e) => e.seriesInfo.volume)
        .whereType<double>();
    readUpTo = read.isNotEmpty ? read.reduce((a, b) => a > b ? a : b) : null;

    // the first volume after the last one read that isn't read yet
    final unread = books
        .where((e) =>
            !wasFinished(e) &&
            e.seriesInfo.volume != null &&
            (readUpTo == null || e.seriesInfo.volume! > readUpTo!))
        .map((e) => e.seriesInfo.volume!)
        .toList()
      ..sort();
    if (unread.isNotEmpty) {
      next = unread.first;
      nextIsOwned = true;
    } else if (readUpTo != null &&
        readUpTo! == readUpTo!.roundToDouble() &&
        !completed) {
      next = readUpTo! + 1;
      nextIsOwned = false;
    }

    missing = [
      ..._missingVolumes(numbered).map((e) => '$e'),
      ..._missingPair(allBooks, VolumeKind.upperLower, '上', '下'),
      ..._missingPair(allBooks, VolumeKind.firstLast, '前編', '後編'),
    ];
  }

  double? readUpTo;
  double? next;
  bool nextIsOwned = false;

  // a volume has the tag 完結
  bool completed = false;

  // e.g. "3", "下"
  List<String> missing = const [];

  // only 上 or only 下, 中 can't be known to be missing
  static List<String> _missingPair(
    List<Book> books,
    VolumeKind kind,
    String first,
    String last,
  ) {
    final volumes = books
        .where((e) => e.seriesInfo.kind == kind)
        .map((e) => e.seriesInfo.volume)
        .toSet();

    if (volumes.contains(1) && !volumes.contains(3)) return [last];
    if (volumes.contains(3) && !volumes.contains(1)) return [first];
    return const [];
  }

  static List<int> _missingVolumes(Set<double> volumes) {
    if (volumes.isEmpty) return const [];

    final last = volumes.reduce((a, b) => a > b ? a : b).floor();
    // e.g. a number in the title that isn't a volume
    if (last > 300) return const [];

    final missing = [
      for (var i = 1; i < last; i++)
        if (!volumes.contains(i.toDouble())) i,
    ];
    return missing.length > 50 ? const [] : missing;
  }
}

/// e.g. "3" or "10.5"
String formatVolume(double volume) => volume == volume.roundToDouble()
    ? volume.toInt().toString()
    : volume.toString();

/// e.g. "3", "上" or "前編"
String volumeLabel(SeriesInfo info) {
  final volume = info.volume;
  if (volume == null) return '';

  switch (info.kind) {
    case VolumeKind.upperLower:
      return volume == 1 ? '上' : (volume == 2 ? '中' : '下');
    case VolumeKind.firstLast:
      return volume == 1 ? '前編' : (volume == 2 ? '中編' : '後編');
    case VolumeKind.number:
    case null:
      return formatVolume(volume);
  }
}

/// The pinned books first, keeping the order. A series is pinned if one
/// of its books is.
List<Book> pinnedFirst(List<Book> books, Map<int, SeriesGroup> groups) {
  bool isPinned(Book book) =>
      book.pinned || (groups[book.id]?.books.any((e) => e.pinned) ?? false);

  final pinned = books.where(isPinned).toList();
  if (pinned.isEmpty) return books;
  return [...pinned, ...books.where((e) => !isPinned(e))];
}
