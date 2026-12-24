import 'package:flutter/foundation.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// How far the shelf is classified
class ClassifyProgress {
  const ClassifyProgress(this.done, this.total, {this.stopped = false});

  final int done;
  final int total;

  /// The catalogs couldn't be reached: what is left waits for another time
  final bool stopped;

  bool get running => !stopped && done < total;
}

/// Asks the catalogs of libraries for the codes of the books that were on
/// the shelf before the app kept them. One book at a time, as the catalogs
/// are public, and one book for all the volumes of a series.
class ShelfClassifier {
  ShelfClassifier({
    Future<List<NDLSearchResult>> Function(Book book)? byTitle,
    Future<BookLookupResult> Function(String isbn)? byISBN,
    required this.save,
  })  : _byTitle = byTitle ?? _japanSearch,
        _byISBN =
            byISBN ?? ((isbn) => NDLSearchService().lookupISBN(isbn: isbn));

  final Future<List<NDLSearchResult>> Function(Book book) _byTitle;
  final Future<BookLookupResult> Function(String isbn) _byISBN;

  /// Keeps the codes by the ids of the books, empty for those that no
  /// catalog has
  final Future<void> Function(Map<int, String> codes, {required bool last})
      save;

  /// That of the shelf, which goes on while the app is open
  static ShelfClassifier shelf = _ofShelf();

  static ShelfClassifier _ofShelf() {
    var unshown = 0;
    return ShelfClassifier(
      // the shelf isn't drawn again for each book
      save: (codes, {required last}) => bookCubit.setClassifications(codes,
          refresh: ++unshown % 10 == 0 || last),
    );
  }

  static final _quick = JapaneseQuickSearch();

  static Future<List<NDLSearchResult>> _japanSearch(Book book) => _quick
      .search(book.title, NDLSearchMode.title, japanSearch: true, wait: true);

  /// Null until it was started
  final progress = ValueNotifier<ClassifyProgress?>(null);

  /// The books to be asked about: never those kept from friends, as their
  /// titles are sent
  static List<Book> pending(Iterable<Book> books) => [
        for (final book in books)
          if (book.id != null &&
              !book.deleted &&
              book.classification == null &&
              categoryOf(book) == null &&
              !hasTag(book, privateTag) &&
              book.isbn != null &&
              NDLSearchService.isJapaneseISBN(book.isbn!))
            book,
      ];

  Future<void> run(Iterable<Book> books) async {
    if (progress.value?.running ?? false) return;
    final groups = <String, List<Book>>{};
    for (final book in pending(books)) {
      groups
          .putIfAbsent(book.seriesInfo.seriesKey ?? 'book ${book.id}', () => [])
          .add(book);
    }
    final total = groups.values.fold<int>(0, (sum, e) => sum + e.length);
    var done = 0;
    var failures = 0;
    var asked = 0;
    progress.value = ClassifyProgress(0, total);
    for (final group in groups.values) {
      final codes = await _codesOf(group.first);
      if (codes == null) {
        // no connection, or asked too much
        asked++;
        if (++failures == 2) break;
        continue;
      }
      failures = 0;
      try {
        await save({for (final book in group) book.id!: codes},
            last: ++asked == groups.length);
      } catch (_) {
        break;
      }
      done += group.length;
      progress.value = ClassifyProgress(done, total);
    }
    if (done < total) {
      // those kept so far are shown
      if (done > 0) await save(const {}, last: true);
      progress.value = ClassifyProgress(done, total, stopped: true);
    }
  }

  // empty when no catalog has it, null when they weren't reached
  Future<String?> _codesOf(Book book) async {
    final isbn = normalizeISBN(book.isbn!);
    for (final found in await _byTitle(book)) {
      if (found.isbn == isbn && found.classification != null) {
        return found.classification;
      }
    }
    final result = await _byISBN(isbn!);
    return result.failed ? null : result.book?.classification ?? '';
  }
}
