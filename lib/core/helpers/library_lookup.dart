import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// Books in the library with the same ISBN, or the same volume of the same
/// series, e.g. to warn before a book is added twice
List<Book> findDuplicates(Book book, Iterable<Book> library) {
  final isbn = _isbnKey(book.isbn);
  final seriesKey = book.seriesInfo.seriesKey;
  final volume = book.seriesInfo.volume;

  return library.where((other) {
    if (book.id != null && other.id == book.id) return false;

    if (isbn != null && _isbnKey(other.isbn) == isbn) return true;

    // books named by hand can be in a series without a volume
    return seriesKey != null &&
        volume != null &&
        other.seriesInfo.seriesKey == seriesKey &&
        other.seriesInfo.volume == volume;
  }).toList();
}

/// Books in the library with the ISBN
List<Book> findByISBN(String isbn, Iterable<Book> library) {
  final key = _isbnKey(isbn);
  if (key == null) return const [];

  return library.where((e) => _isbnKey(e.isbn) == key).toList();
}

/// The ISBNs of [library] as compared, to tell many ISBNs at once
Set<String> isbnKeysOf(Iterable<Book> library) => {
      for (final book in library) _isbnKey(book.isbn)
    }.whereType<String>().toSet();

/// Whether one of [isbns] is in [keys] from [isbnKeysOf]
bool hasAnyISBN(Set<String> keys, Iterable<String> isbns) =>
    isbns.any((isbn) => keys.contains(_isbnKey(isbn)));

// ISBN-10 and ISBN-13 of the same book are the same key
String? _isbnKey(String? isbn) {
  if (isbn == null) return null;

  final text = isbn.trim();
  if (text.isEmpty) return null;

  return normalizeISBN(text) ?? text.replaceAll(RegExp(r'[\s-]'), '');
}

/// The same ISBN and volume rules as findDuplicates, indexed for a batch
/// of new books. Skipped editions must not reserve a different volume.
class NewBookIndex {
  NewBookIndex(Iterable<Book> library) {
    for (final book in library) {
      _record(book);
    }
  }

  final _isbns = <String>{};
  final _volumes = <String, Set<double>>{};

  void _record(Book book) {
    final key = _isbnKey(book.isbn);
    if (key != null) _isbns.add(key);
    final info = book.seriesInfo;
    if (info.seriesKey != null && info.volume != null) {
      (_volumes[info.seriesKey!] ??= <double>{}).add(info.volume!);
    }
  }

  bool reserve(Book book) {
    final info = book.seriesInfo;
    if (_isbns.contains(_isbnKey(book.isbn)) ||
        _volumes[info.seriesKey]?.contains(info.volume) == true) {
      return false;
    }
    _record(book);
    return true;
  }
}
