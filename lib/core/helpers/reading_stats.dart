import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/model/book.dart';

/// Whether the book was read to the end, now or before: a book read again
/// or left on a later reading still counts for the times it was finished
bool wasFinished(Book book) =>
    book.status == BookStatus.read ||
    book.readings.any((reading) => reading.finishDate != null);

/// The books read to the end, for statistics: a book read again or left
/// on a later reading is a copy with only its finished readings. A copy
/// isn't to be saved or opened, it has lost its other readings.
List<Book> finishedForStats(List<Book> books) => [
      for (final book in books)
        if (book.status == BookStatus.read)
          book
        else if (wasFinished(book))
          book.copyWith(readings: [
            for (final reading in book.readings)
              if (reading.finishDate != null) reading,
          ]),
    ];

/// The books finished in the year and month (1-12), each book once.
/// Without a year, all the books; without a month, the whole year.
List<Book> booksFinishedIn(List<Book> books, {int? year, int? month}) {
  if (year == null && month == null) return books;

  return books
      .where((book) => book.readings.any((reading) {
            final date = reading.finishDate;
            return date != null &&
                (year == null || date.year == year) &&
                (month == null || date.month == month);
          }))
      .toList();
}

/// e.g. the authors read the most, with the number of books of each
List<MapEntry<String, int>> topCounts(
  List<Book> books,
  Iterable<String?> Function(Book book) namesOf, {
  int limit = 10,
  bool exact = false,
}) {
  // the first spelling is shown for names that differ only in width or case
  final names = <String, String>{};
  final counts = <String, int>{};
  for (final book in books) {
    final keys = <String>{};
    for (final name in namesOf(book)) {
      final trimmed = name?.trim();
      if (trimmed == null || trimmed.isEmpty) continue;

      final key = exact ? trimmed : normalizeForSearch(trimmed);
      names.putIfAbsent(key, () => trimmed);
      if (keys.add(key)) counts[key] = (counts[key] ?? 0) + 1;
    }
  }

  final keys = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return [
    for (final key in keys.take(limit)) MapEntry(names[key]!, counts[key]!),
  ];
}

/// The number of manga (by the tag マンガ) and of the other books
MapEntry<int, int> mangaCount(List<Book> books) {
  final manga = books.where((e) => hasTag(e, mangaTag)).length;
  return MapEntry(manga, books.length - manga);
}

/// Books as a pile, e.g. the books to read (積読)
class BookPile {
  BookPile(List<Book> books)
      : count = books.length,
        pages = books.fold(0, (sum, e) => sum + (e.pages ?? 0)),
        heightCm = books.fold<double>(
              0,
              (sum, e) =>
                  sum + (e.pages ?? _guessedPages) * _mmPerPage + _mmPerCover,
            ) /
            10;

  final int count;

  // of the books with pages
  final int pages;

  // a page is half a sheet of about 0.1 mm, and books without pages
  // count as average books
  final double heightCm;

  static const _guessedPages = 200;
  static const _mmPerPage = 0.05;
  static const _mmPerCover = 1.0;
}

/// Days to read the books at the pace of the last 90 days,
/// by pages if all of them have pages, else by books. Null without a pace.
int? daysToRead(
  List<Book> toRead,
  List<Book> finished, {
  required DateTime now,
}) {
  const days = 90;
  final since = now.subtract(const Duration(days: days));

  var finishedBooks = 0;
  var finishedPages = 0;
  var allFinishedHavePages = true;
  for (final book in finished) {
    for (final reading in book.readings) {
      final date = reading.finishDate;
      if (date == null || date.isBefore(since) || date.isAfter(now)) continue;
      finishedBooks++;
      finishedPages += book.pages ?? 0;
      if ((book.pages ?? 0) <= 0) allFinishedHavePages = false;
    }
  }
  if (finishedBooks == 0 || toRead.isEmpty) return null;

  final pagesToRead = toRead.fold<int>(0, (sum, e) => sum + (e.pages ?? 0));
  final allHavePages = toRead.every((e) => (e.pages ?? 0) > 0);
  if (allHavePages && allFinishedHavePages && finishedPages > 0) {
    return (pagesToRead / (finishedPages / days)).ceil();
  }
  return (toRead.length / (finishedBooks / days)).ceil();
}

/// How much of the book is read, 0-1, null without pages or a page
double? readingProgress(Book book) {
  final pages = book.pages;
  final page = book.currentPage;
  if (pages == null || pages <= 0 || page == null) return null;
  return (page / pages).clamp(0.0, 1.0).toDouble();
}
