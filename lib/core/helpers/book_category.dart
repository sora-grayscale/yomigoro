import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';

/// The kind of a book, as a bookshop would shelve it. Kept by name.
enum BookCategory {
  manga(LocaleKeys.category_manga),
  novel(LocaleKeys.category_novel),
  literature(LocaleKeys.category_literature),
  business(LocaleKeys.category_business),
  tech(LocaleKeys.category_tech),
  practical(LocaleKeys.category_practical),
  culture(LocaleKeys.category_culture),
  children(LocaleKeys.category_children);

  const BookCategory(this.label);

  /// The key of its name in the translations
  final String label;

  static BookCategory? of(String? name) =>
      name == null ? null : values.asNameMap()[name];
}

final _ndcCode = RegExp(r'^[A-Z]*(\d{3}(?:\.\d+)?)');
final _children = RegExp(r'^Y(?:7|8|17)(?:\D|$)');
final _mook = RegExp(r'^Y9[34](?:\D|$)');
final _jaLetters = RegExp(r'^K[GH]\d');
final _novel = RegExp(r'^9\d3');
final _letters = RegExp('^9');
// reportage, and the lives of writers
final _aboutLetters = RegExp(r'^(?:9\d6|910\.26)');
final _business = RegExp(r'^(?:159|33|67)');
final _tech = RegExp(r'^(?:007|4[0-8]|5[0-8])');
final _practical = RegExp(r'^(?:59|498|78|79|8|29)');

/// The category of a book with the codes libraries gave it, kept as
/// "ndc:913.6;ndlc:KH971;genre:漫画;for:児童", or null when they tell
/// nothing: it isn't guessed. The same as core/category of the Go core,
/// both are checked with core/testdata/category.json.
BookCategory? categoryOfCodes(String? codes) {
  if (codes == null || codes.isEmpty) return null;
  final ndc = <String>[];
  final ndlc = <String>[];
  var manga = false;
  var forChildren = false;
  for (final part in codes.split(';')) {
    final trimmed = part.trim();
    final colon = trimmed.indexOf(':');
    if (colon < 0) continue;
    final code = trimmed.substring(colon + 1);
    switch (trimmed.substring(0, colon)) {
      case 'ndc':
        // 080 and the like are series of all subjects, e.g. 新書
        final number = _ndcCode.firstMatch(code)?[1];
        if (number != null && !number.startsWith('08')) ndc.add(number);
        break;
      case 'ndlc':
        ndlc.add(code);
        break;
      case 'genre':
        manga = manga || code.contains('漫画');
        break;
      case 'for':
        forChildren = forChildren || code == '児童';
        break;
    }
  }
  bool has(List<String> codes, RegExp code) => codes.any(code.hasMatch);

  // 726.101 is about manga
  if (manga || ndc.contains('726.1') || ndlc.any((e) => e.startsWith('Y84'))) {
    return BookCategory.manga;
  }
  if (forChildren || ndc.contains('726.6') || has(ndlc, _children)) {
    return BookCategory.children;
  }
  // a guide to a novel has its number
  if (has(ndlc, _mook)) return BookCategory.practical;
  if (has(ndc, _aboutLetters)) return BookCategory.culture;
  if (has(ndc, _novel)) return BookCategory.novel;
  if (has(ndc, _letters)) return BookCategory.literature;
  if (has(ndc, _business)) return BookCategory.business;
  if (has(ndc, _practical)) return BookCategory.practical;
  if (has(ndc, _tech)) return BookCategory.tech;
  if (ndc.isNotEmpty) return BookCategory.culture;
  // older paperbacks have no NDC
  if (has(ndlc, _jaLetters)) return BookCategory.literature;
  return null;
}

/// The category of [book]: the one chosen by hand, else a manga by its tag,
/// else by its codes
BookCategory? categoryOf(Book book) =>
    BookCategory.of(book.category) ??
    (hasTag(book, mangaTag)
        ? BookCategory.manga
        : categoryOfCodes(book.classification));

/// [book] put in [category] by hand, or back to where its codes put it with
/// null. The manga tag, which Openreads has too, goes along.
Book withCategory(Book book, BookCategory? category) {
  final changed = book.copyWith();
  changed.category = category?.name;
  final shown = category ?? categoryOfCodes(book.classification);
  // the tag was given for the category taken back, else it's of its own
  if (shown == null && book.category != BookCategory.manga.name) {
    return changed;
  }
  final manga = shown == BookCategory.manga;
  if (manga != hasTag(book, mangaTag)) {
    changed.tags = tagsWith(book, mangaTag, added: manga);
  }
  return changed;
}

/// The categories to choose from in a list, in their order; none when they
/// tell nothing apart. The one chosen, [and], is always among them.
List<BookCategory> categoriesIn(Iterable<Book> books, {BookCategory? and}) {
  final found = {for (final book in books) categoryOf(book)};
  if (found.length < 2 && and == null) return const [];
  return [
    for (final category in BookCategory.values)
      if (category == and || found.contains(category)) category,
  ];
}
