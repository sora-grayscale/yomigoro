import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/model/book.dart';

final _list = RegExp(r'\s*[,、，／/;；&＆]\s*');
final _japanese =
    RegExp(r'[\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}]', unicode: true);

// what a person did for the book: after a space or in brackets, so that
// 遠藤周作 keeps its last character
const _roles = '原作|原案|作画|漫画|著者|著|作|絵|画|イラスト|写真|文|'
    '編著|編集|編|監修|監訳|共訳|翻訳|訳者|訳|解説';
final _role = RegExp('(?:\\s+|[（(\\[【]\\s*)($_roles)\\s*[)）\\]】]?\$');

// they are of the book, but it isn't found by them
const _helpers = {'監修', '監訳', '共訳', '翻訳', '訳者', '訳', '解説', '編集', '編'};

/// A person who made a book
class Author {
  Author._(this.name, this.key, {required this.helped});

  final String name;

  /// The same for 夏目 漱石 and 夏目漱石
  final String key;

  /// A translator, an editor and the like
  final bool helped;
}

/// The same for a name written with and without spaces, or in the wide and
/// the narrow letters
String authorKey(String name) => normalizeForSearch(name).replaceAll(' ', '');

final _cache = <String, List<Author>>{};

/// The people in the author field of a book, "山田鐘人 原作, アベツカサ 作画",
/// in its order and each once
List<Author> authorsIn(String field) {
  if (_cache.length > 5000) _cache.clear();
  return _cache.putIfAbsent(field, () => _parse(field));
}

List<Author> _parse(String field) {
  final found = <String, Author>{};
  for (final part in _split(field.trim())) {
    final role = _role.firstMatch(part);
    final name = (role == null ? part : part.substring(0, role.start)).trim();
    final key = authorKey(name);
    if (key.isEmpty) continue;
    found.putIfAbsent(
        key, () => Author._(name, key, helped: _helpers.contains(role?[1])));
  }
  return found.values.toList();
}

List<String> _split(String field) {
  final parts = field.split(_list);
  // "Smith, John" is one person, "Neil Gaiman, Terry Pratchett" two
  if (parts.length == 2 &&
      !_japanese.hasMatch(field) &&
      field.contains(',') &&
      !parts.first.contains(' ')) {
    return [field];
  }
  return parts;
}

/// Who a book is put under: the first who wrote it, else the first there is
Author? mainAuthor(Book book) {
  final authors = authorsIn(book.author);
  if (authors.isEmpty) return null;
  return authors.firstWhere((e) => !e.helped, orElse: () => authors.first);
}

/// The books of an author in a list
class AuthorShelf {
  AuthorShelf(this.name, this.books);

  /// Empty for the books that have no author
  final String name;

  /// With a series as one of them if they were so in the list
  final List<Book> books;
}

/// The books of each author together, the authors by the reading of their
/// names, or those with the most books first, and the books in the order of
/// the list; those of nobody are last
List<AuthorShelf> shelvesByAuthor(
  List<Book> sorted, {
  bool isAsc = true,
  bool mostFirst = false,
}) {
  final names = <String, String>{};
  final readings = <String, String>{};
  final books = <String, List<Book>>{};
  for (final book in sorted) {
    final author = mainAuthor(book);
    final key = author?.key ?? '';
    names.putIfAbsent(key, () => author?.name ?? '');
    // the reading is of the whole field
    final reading = book.authorReading;
    if (reading != null && reading.isNotEmpty) {
      readings.putIfAbsent(key, () => reading);
    }
    books.putIfAbsent(key, () => []).add(book);
  }

  String sortKey(String key) => '${kanaFold(readings[key] ?? key)}\u0000$key';
  final keys = books.keys.where((e) => e.isNotEmpty).toList()
    ..sort((a, b) {
      final byCount =
          mostFirst ? books[b]!.length.compareTo(books[a]!.length) : 0;
      return byCount != 0 ? byCount : sortKey(a).compareTo(sortKey(b));
    });
  return [
    for (final key in [
      ...isAsc ? keys : keys.reversed,
      if (books.containsKey('')) '',
    ])
      AuthorShelf(names[key]!, books[key]!),
  ];
}

/// Whether the person called [name] made [book], in any way
bool isBy(Book book, String name) {
  final wanted = authorsIn(name).map((e) => e.key).toSet();
  if (wanted.isEmpty) return book.author == name;
  return authorsIn(book.author).any((e) => wanted.contains(e.key));
}
