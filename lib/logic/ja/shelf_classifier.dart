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
    Future<Book?> Function(int id)? now,
    required this.save,
  })  : _now = now ?? ((id) => bookCubit.repository.getBook(id)),
        _byTitle = byTitle ?? _japanSearch,
        _byISBN =
            byISBN ?? ((isbn) => NDLSearchService().lookupISBN(isbn: isbn));

  final Future<List<NDLSearchResult>> Function(Book book) _byTitle;
  final Future<BookLookupResult> Function(String isbn) _byISBN;

  /// Keeps the codes the books have now, empty for those that no catalog has
  final Future<void> Function(List<Book> books, {required bool last}) save;

  /// The book as it is now, null when it's gone
  final Future<Book?> Function(int id) _now;

  /// That of the shelf, which goes on while the app is open
  static ShelfClassifier shelf = _ofShelf();

  static ShelfClassifier _ofShelf() {
    var unshown = 0;
    return ShelfClassifier(
      // the shelf isn't drawn again for each book
      save: (books, {required last}) {
        unshown++;
        return bookCubit.setClassifications(books,
            refresh: last || unshown == 10 || unshown % 100 == 0);
      },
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
    progress.value = ClassifyProgress(0, total);
    outer:
    for (final group in groups.values) {
      // the others of the group have the codes of the first book found
      while (group.isNotEmpty) {
        final book = group.removeAt(0);
        final _Answer? answer;
        try {
          answer = await _codesOf(book);
        } catch (_) {
          // it can be started again, and isn't left as if it went on
          break outer;
        }
        if (answer == null) {
          // no connection, or asked too much
          if (++failures == 2) break outer;
          break;
        }
        if (answer.skipped) {
          done++;
          continue;
        }
        failures = 0;
        final found = [book, if (answer.codes.isNotEmpty) ...group];
        if (answer.codes.isNotEmpty) group.clear();
        try {
          await save([
            for (final each in found)
              each.copyWith(classification: answer.codes),
          ], last: false);
        } catch (_) {
          break outer;
        }
        done += found.length;
        progress.value = ClassifyProgress(done, total);
      }
    }
    // those kept so far are shown
    try {
      if (done > 0) await save(const [], last: true);
    } catch (_) {
      // kept all the same
    }
    progress.value = ClassifyProgress(done, total, stopped: done < total);
  }

  /// Null when the catalogs weren't reached
  Future<_Answer?> _codesOf(Book asked) async {
    if (!await _isStill(asked)) return const _Answer.skip();
    final isbn = normalizeISBN(asked.isbn!);
    for (final found in await _byTitle(asked)) {
      final codes = found.classification;
      if (found.isbn == isbn && codes != null) return _Answer(codes);
    }
    // it may have been kept from friends meanwhile
    if (!await _isStill(asked)) return const _Answer.skip();
    final result = await _byISBN(isbn!);
    return result.failed ? null : _Answer(result.book?.classification ?? '');
  }

  /// Whether [asked] is to be asked about as it is now
  Future<bool> _isStill(Book asked) async {
    final book = await _now(asked.id!);
    return book != null &&
        pending([book]).isNotEmpty &&
        book.isbn == asked.isbn &&
        book.title == asked.title;
  }
}

/// The codes of a book, empty when no catalog has it, or that it isn't to
/// be asked about any more
class _Answer {
  const _Answer(this.codes) : skipped = false;
  const _Answer.skip()
      : codes = '',
        skipped = true;

  final String codes;
  final bool skipped;
}
