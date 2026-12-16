import 'package:openreads/model/book.dart';

enum BookIssue { missingTitle, missingAuthor, shortTotal, datesReversed }

/// Imported books can have an unknown author. Allow corrections without
/// making the reader invent one, while protecting an existing author.
BookIssue? validateBook(Book book, {required bool originallyAnonymous}) {
  if (book.title.trim().isEmpty) return BookIssue.missingTitle;
  if (book.author.trim().isEmpty && !originallyAnonymous) {
    return BookIssue.missingAuthor;
  }
  final total = book.pages;
  if (total != null && total < (book.currentPage ?? 0)) {
    return BookIssue.shortTotal;
  }
  for (final reading in book.readings) {
    final start = reading.startDate;
    final end = reading.finishDate;
    if (start != null && end != null && end.isBefore(start)) {
      return BookIssue.datesReversed;
    }
  }
  return null;
}
