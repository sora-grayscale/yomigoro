import 'package:easy_localization/easy_localization.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';

/// A tab of the shelf. ほしい is one, though it's no status: its books are
/// for later and have the tag of wanted books.
enum ShelfTab {
  read,
  inProgress,
  forLater,
  wanted,
  unfinished;

  /// The tab [book] is in
  static ShelfTab of(Book book) => values.firstWhere((tab) =>
      tab.status == book.status &&
      (tab.status != BookStatus.forLater ||
          hasTag(book, wantTag) == (tab == wanted)));

  /// The status of the books in it
  BookStatus get status {
    switch (this) {
      case ShelfTab.read:
        return BookStatus.read;
      case ShelfTab.inProgress:
        return BookStatus.inProgress;
      case ShelfTab.forLater:
      case ShelfTab.wanted:
        return BookStatus.forLater;
      case ShelfTab.unfinished:
        return BookStatus.unfinished;
    }
  }

  String get title {
    switch (this) {
      case ShelfTab.read:
        return LocaleKeys.books_finished.tr();
      case ShelfTab.inProgress:
        return LocaleKeys.books_in_progress.tr();
      case ShelfTab.forLater:
        return LocaleKeys.books_for_later.tr();
      case ShelfTab.wanted:
        return LocaleKeys.wanted_books.tr();
      case ShelfTab.unfinished:
        return LocaleKeys.books_unfinished.tr();
    }
  }
}
