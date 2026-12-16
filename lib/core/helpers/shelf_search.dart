import 'package:diacritic/diacritic.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';

// Searching the books on the shelf: what was typed is looked for in the
// title, the readings, the author, the series, the ISBN, the tags, the
// publisher and label, and the notes and review. Every word has to be
// found somewhere ("村上 ノルウェイ"); the books are ranked by where.

/// A book found, with the part of its notes or review that matched when
/// the notes are where a word was found
class ShelfMatch {
  const ShelfMatch._(this.book, this.score, this._fields, {this.snippet});

  final _Fields _fields;

  final Book book;
  final int score;
  final String? snippet;
}

// parts of a list (tags, title and subtitle) don't run into each other
const _separator = '\u0001';

// accented Latin letters, which are rare in Japanese books: the slow part
// of folding is done only for text that has them
final _accented = RegExp('[\u00C0-\u024F\u1E00-\u1EFF\u0300-\u036F]');

// punctuation and symbols left after foldTitle (★, ♪, ※, emoji), told by
// their blocks as a Unicode-class regex is slow on thousands of notes
bool _isSymbol(int r) =>
    (r >= 0x20 &&
        r < 0x80 &&
        !(r >= 0x30 && r <= 0x39) &&
        !(r >= 0x41 && r <= 0x5A) &&
        !(r >= 0x61 && r <= 0x7A)) ||
    (r >= 0xA1 && r <= 0xBF) ||
    r == 0xD7 ||
    r == 0xF7 ||
    (r >= 0x2000 && r <= 0x2BFF) ||
    (r >= 0x3000 && r <= 0x303F && r != 0x3005 && r != 0x3006 && r != 0x3007) ||
    r == 0x30FB ||
    (r >= 0xFE30 && r <= 0xFE4F) ||
    (r >= 0x1F000 && r <= 0x1FAFF);

/// Text as it's compared: widths, old kanji, kana, case, accents,
/// punctuation and spaces folded
String shelfFold(String text) {
  var folded = foldTitle(text);
  if (_accented.hasMatch(folded)) folded = removeDiacritics(folded);
  // kanaFold and the symbols in one pass: katakana to hiragana
  final buffer = StringBuffer();
  for (final rune in folded.runes) {
    if (rune >= 0x30A1 && rune <= 0x30F6) {
      buffer.writeCharCode(rune - 0x60);
    } else if (!_isSymbol(rune) && rune != 0x09) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

// what the folded fields were made from: a book changed in place (its tags
// set) has other strings, and its fields are folded again
List<Object?> _sourceOf(Book book, String? memos) => [
      book.title,
      book.subtitle,
      book.titleReading,
      book.author,
      book.authorReading,
      book.seriesName,
      book.tags,
      book.publisher,
      book.label,
      book.notes,
      book.myReview,
      book.isbn,
      memos,
    ];

// readings are written as they sound (わがはい わ ねこ), what's typed as
// it's spelled (わがはいはねこ): both get the looser spelling
String _spoken(String folded) => folded
    .replaceAll('ー', '')
    .replaceAll('わ', 'は')
    .replaceAll('を', 'お')
    .replaceAll('え', 'へ')
    .replaceAll('ぢ', 'じ')
    .replaceAll('づ', 'ず');

class _Fields {
  _Fields(Book book, String? memos)
      : source = _sourceOf(book, memos),
        title = shelfFold('${book.title}$_separator${book.subtitle ?? ''}'),
        titleReading = _spoken(shelfFold(book.titleReading ?? '')),
        author = shelfFold(book.author),
        authorReading = _spoken(shelfFold(book.authorReading ?? '')),
        volume = book.seriesInfo.volume,
        baseTitle = shelfFold(book.seriesInfo.baseTitle),
        series = shelfFold([book.seriesName ?? '', book.seriesInfo.baseTitle]
            .join(_separator)),
        tags = (book.tags ?? '')
            .split('|||||')
            .where((e) => e.isNotEmpty)
            .map(shelfFold)
            .toList(),
        publisher = shelfFold(
            [book.publisher ?? '', book.label ?? ''].join(_separator)),
        notes = shelfFold([
          book.notes ?? '',
          book.myReview ?? '',
          // each memo on its own: a word isn't found across two
          (memos ?? '').replaceAll('\n', _separator),
        ].join(_separator)),
        isbn = _shelfISBN(book.isbn);

  final List<Object?> source;
  final String title;
  final String titleReading;
  final String author;
  final String authorReading;
  final double? volume;
  final String baseTitle;
  final String series;
  final List<String> tags;
  final String publisher;
  final String notes;
  final String isbn;
}

// the fields of a book are folded once, not at every letter typed, and
// kept by its id: the books are loaded again after every change, and only
// a book whose text changed is folded again
final _prepared = <int, _Fields>{};

bool _sameSource(List<Object?> a, List<Object?> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// the text of the memos (読書メモ) of each book, by id
Map<int, String> _memos = const {};

_Fields _fieldsOf(Book book) {
  final id = book.id;
  final memos = id == null ? null : _memos[id];
  final cached = id == null ? null : _prepared[id];
  if (cached != null && _sameSource(cached.source, _sourceOf(book, memos))) {
    return cached;
  }
  final fields = _Fields(book, memos);
  if (id != null) _prepared[id] = fields;
  return fields;
}

/// Folds the books for searching a few at a time between frames, e.g. when
/// the search opens, so the first letter typed doesn't wait for all of them
Future<void> prepareShelfSearch(
  List<Book> books, {
  Map<int, String> memos = const {},
}) async {
  _memos = memos;
  for (var i = 0; i < books.length; i++) {
    _fieldsOf(books[i]);
    if (i % 100 == 99) await Future<void>.delayed(Duration.zero);
  }
}

String _shelfISBN(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  if (_plainISBN13.hasMatch(raw)) return raw;
  return normalizeISBN(raw) ?? _digits(raw);
}

final _plainISBN13 = RegExp(r'^\d{13}$');

String _digits(String text) => text.replaceAll(RegExp(r'[^0-9Xx]'), '');

int _textScore(String field, String word, int prefix, int contains) {
  if (field.isEmpty) return 0;
  if (field.startsWith(word)) return prefix;
  return field.contains(word) ? contains : 0;
}

class _Word {
  _Word(this.raw, this.text)
      : spoken = _spoken(text),
        isbn = _partialISBN(raw);

  final String raw;
  final String text;
  final String spoken;
  final String? isbn;

  static String? _partialISBN(String raw) {
    final ascii = foldWidth(raw);
    if (!RegExp(r'^\d[\d-]{6,}[\dXx]$').hasMatch(ascii)) return null;
    final digits = _digits(ascii).toUpperCase();
    return digits.length >= 8 ? digits : null;
  }
}

int _wordScore(_Fields f, _Word term) {
  final word = term.text;
  var best = _textScore(f.title, word, 100, 80);
  if (best != 0) return best;
  void take(int score) {
    if (score > best) best = score;
  }

  take(_textScore(f.titleReading, term.spoken, 75, 65));
  take(_textScore(f.author, word, 70, 60));
  take(_textScore(f.authorReading, term.spoken, 70, 60));
  if (best != 0) return best;
  if (f.series.contains(word)) return 55;
  for (final tag in f.tags) {
    take(tag == word ? 50 : _textScore(tag, word, 45, 45));
  }
  final isbn = term.isbn;
  if (isbn != null && f.isbn.toUpperCase().contains(isbn)) return 50;
  if (best != 0) return best;
  if (f.publisher.contains(word)) return 35;
  return f.notes.contains(word) ? 20 : 0;
}

/// [books] that have every word of [query], best first. [memos] are the
/// text of the memos (読書メモ) of each book, by id, searched as the notes.
List<ShelfMatch> searchShelf(
  List<Book> books,
  String query, {
  Map<int, String> memos = const {},
}) {
  _memos = memos;
  // an ISBN typed or scanned, with hyphens or spaces, full width, ISBN-10
  // or 13: the books with it, and only them
  if (isISBN(query)) {
    final asked = normalizeISBN(query);
    if (asked == null) return const [];
    final matches = <ShelfMatch>[];
    for (final book in books) {
      // A scan can arrive before preparation has finished. Don't process
      // titles, notes and series for thousands of unrelated books.
      if (_shelfISBN(book.isbn) == asked) {
        matches.add(ShelfMatch._(book, 120, _fieldsOf(book)));
      }
    }
    return matches;
  }

  final raws =
      query.split(RegExp(r'[\s　]+')).where((e) => e.isNotEmpty).toList();
  final words = <_Word>[];
  for (final raw in raws) {
    final word = shelfFold(raw);
    if (word.isEmpty) continue;
    words.add(_Word(raw, word));
  }
  if (words.isEmpty) return const [];

  final found = <ShelfMatch>[];
  for (final book in books) {
    final fields = _fieldsOf(book);
    var total = 0;
    String? inNotes;
    for (final word in words) {
      final score = _wordScore(fields, word);
      if (score == 0) {
        total = 0;
        break;
      }
      if (score == 20) inNotes ??= word.raw;
      total += score;
    }
    if (total == 0) continue;
    found.add(ShelfMatch._(
      book,
      total,
      fields,
      snippet: inNotes == null ? null : _snippet(book, inNotes),
    ));
  }

  found.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    // volumes in order: 2 before 10
    final fa = a._fields;
    final fb = b._fields;
    final bySeries = fa.baseTitle.compareTo(fb.baseTitle);
    if (bySeries != 0) return bySeries;
    final byVolume = (fa.volume ?? 0).compareTo(fb.volume ?? 0);
    if (byVolume != 0) return byVolume;
    return fa.title.compareTo(fb.title);
  });
  return found;
}

// [text] from [start] to [end], not splitting a character outside the
// basic plane (an emoji is two code units)
String _cut(String text, int start, int end) {
  bool low(int i) =>
      i > 0 &&
      i < text.length &&
      text.codeUnitAt(i) >= 0xDC00 &&
      text.codeUnitAt(i) <= 0xDFFF;
  if (low(start)) start--;
  if (low(end)) end++;
  return text.substring(start, end);
}

// the words around [word] in the notes or the review, on one line
String? _snippet(Book book, String word) {
  final memos = book.id == null ? null : _memos[book.id];
  // each memo on its own, not run into the next one
  final texts = [book.notes, book.myReview, ...?memos?.split('\n')];
  for (final text in texts) {
    if (text == null || text.trim().isEmpty) continue;
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final at = line.toLowerCase().indexOf(word.toLowerCase());
    // found only once folded (kana, width): the text is shown from the start
    if (at < 0) {
      if (!shelfFold(line).contains(shelfFold(word))) continue;
      return line.length > 60 ? '${_cut(line, 0, 60)}…' : line;
    }
    final start = at > 20 ? at - 20 : 0;
    final end = at + word.length + 40 < line.length
        ? at + word.length + 40
        : line.length;
    return '${start > 0 ? '…' : ''}${_cut(line, start, end)}'
        '${end < line.length ? '…' : ''}';
  }
  return null;
}
