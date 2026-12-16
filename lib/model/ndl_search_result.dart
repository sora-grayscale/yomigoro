import 'package:xml/xml.dart';

const _dcNamespace = 'http://purl.org/dc/elements/1.1/';
const _dcndlNamespace = 'http://ndl.go.jp/dcndl/terms/';
const _dctermsNamespace = 'http://purl.org/dc/terms/';
const _xsiNamespace = 'http://www.w3.org/2001/XMLSchema-instance';

/// Parses an NDL Search OpenSearch (RSS 2.0) response and returns the first
/// item that has the given ISBN, or null if there is none.
///
/// The ISBN search also matches misprinted ISBNs (dcndl:ErrorISBN),
/// so items are checked against the ISBN they really have.
NDLSearchResult? ndlSearchResultFromXml(String str, {required String isbn}) {
  final searchedIsbn = normalizeISBN(isbn);
  if (searchedIsbn == null) return null;

  for (final item in XmlDocument.parse(str).findAllElements('item')) {
    if (_itemISBNs(item).contains(searchedIsbn)) {
      final result = NDLSearchResult.fromXml(item, isbn: searchedIsbn);
      if (result.title.isNotEmpty) return result;
    }
  }

  return null;
}

/// A page of NDL Search results for a keyword search.
class NDLSearchPage {
  NDLSearchPage({required this.totalResults, required this.items});

  final int totalResults;
  final List<NDLSearchResult> items;
}

// Read a lazy XML traversal once, including when it has no matches.
T? _first<T>(Iterable<T> values) {
  final iterator = values.iterator;
  return iterator.moveNext() ? iterator.current : null;
}

/// Parses an NDL Search OpenSearch (RSS 2.0) response of a keyword search.
/// Items with the same ISBN are kept once, in NDL Search's order (the
/// results are ranked afterwards).
NDLSearchPage ndlSearchPageFromXml(String str) {
  final document = XmlDocument.parse(str);
  final total = document
      .findAllElements('totalResults',
          namespaceUri: 'http://a9.com/-/spec/opensearchrss/1.0/')
      .map((e) => int.tryParse(e.innerText.trim()))
      .whereType<int>();

  final seenIsbns = <String>{};
  final items = <NDLSearchResult>[];

  for (final item in document.findAllElements('item')) {
    final isbns = _itemISBNs(item).whereType<String>();
    final isbn = _first(isbns);
    if (isbn != null && seenIsbns.contains(isbn)) continue;
    final result = NDLSearchResult.fromXml(item, isbn: isbn);
    if (result.title.isEmpty) continue;

    if (isbn != null) seenIsbns.add(isbn);
    items.add(result);
  }

  return NDLSearchPage(
    totalResults: _first(total) ?? 0,
    items: items,
  );
}

// the ISBN-13 forms of the ISBNs the item really has (not misprinted ones)
Iterable<String?> _itemISBNs(XmlElement item) =>
    item.findElements('identifier', namespaceUri: _dcNamespace).where((e) {
      final type = e.getAttribute('type', namespaceUri: _xsiNamespace);
      return type == 'dcndl:ISBN' || type == 'dcndl:ISBN13';
    }).map((e) => normalizeISBN(e.innerText));

/// Removes spaces and hyphens and converts full-width characters typed with
/// a Japanese keyboard, e.g. "９７８－４" to "9784".
String _isbnCharacters(String text) {
  final ascii = String.fromCharCodes(text.runes.map((rune) {
    // full-width digits and letters (０-９, Ａ-Ｚ, ａ-ｚ)
    if (rune >= 0xFF10 && rune <= 0xFF19 ||
        rune >= 0xFF21 && rune <= 0xFF3A ||
        rune >= 0xFF41 && rune <= 0xFF5A) {
      return rune - 0xFEE0;
    }
    return rune;
  }));

  // hyphens, dashes, the long vowel mark and the full-width space
  return ascii
      .replaceAll(RegExp('[\\s\\-\u2010-\u2015\u2212\u30FC\uFF0D\u3000]'), '')
      .toUpperCase();
}

/// Returns the ISBN-13 form of an ISBN-10 or ISBN-13 (hyphens are ignored),
/// or null if it isn't one.
String? normalizeISBN(String isbn) {
  final digits = _isbnCharacters(isbn);

  if (RegExp(r'^\d{13}$').hasMatch(digits)) return digits;
  if (!RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) return null;

  final isbn13 = '978${digits.substring(0, 9)}';
  var sum = 0;
  for (var i = 0; i < isbn13.length; i++) {
    sum += int.parse(isbn13[i]) * (i.isEven ? 1 : 3);
  }

  return '$isbn13${(10 - sum % 10) % 10}';
}

/// Whether the text is an ISBN-10 or ISBN-13 with a valid check digit
/// (hyphens and spaces are ignored).
bool isISBN(String text) {
  final digits = _isbnCharacters(text);

  if (RegExp(r'^97[89]\d{10}$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
    }
    return sum % 10 == 0;
  }

  if (RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += (digits[i] == 'X' ? 10 : int.parse(digits[i])) * (10 - i);
    }
    return sum % 11 == 0;
  }

  return false;
}

class NDLSearchResult {
  NDLSearchResult({
    required this.title,
    this.subtitle,
    required this.authors,
    this.publisher,
    this.publicationYear,
    this.pages,
    this.coverUrl,
    this.isbn,
    this.series,
    this.titleReading,
    this.authorReading,
    this.publicationDate,
    this.description,
    this.isManga = false,
    this.volume,
    this.edition,
    this.hasSubtitle = false,
    this.creatorKeys = const [],
    this.creatorReadings = const [],
    this.creatorSurname,
  });

  final String title;
  final String? subtitle;
  final List<String> authors;
  final String? publisher;
  final int? publicationYear;
  final int? pages;
  // NDL Search has no covers, openBD has some
  final String? coverUrl;
  // ISBN-13, null for books without an ISBN
  final String? isbn;
  // e.g. "文春文庫", tells a paperback apart from the hardcover
  final String? series;
  // in katakana, e.g. "トキノニジ" and "ヨシナガナオ"
  final String? titleReading;
  final String? authorReading;
  // e.g. "2024-10" or "2026-04-15"
  final String? publicationDate;
  // openBD only
  final String? description;
  // NDL Search's genre is 漫画 or its classification (NDC) 726.1
  final bool isManga;

  // what tells search results apart, NDL Search only:
  // e.g. "Vol. 13", "巻1", "下" (also part of [subtitle])
  final String? volume;
  // e.g. "新装版" or "ステッカー付き特装版"
  final String? edition;
  // the title had a subtitle, e.g. a side story or a guide to the book
  final bool hasSubtitle;
  // the creators as written, without their role, e.g. "夏目漱石"
  final List<String> creatorKeys;
  // e.g. "ナツメソウセキ"
  final List<String> creatorReadings;
  // the family name of the first creator, e.g. "夏目", which groups the
  // editions of a book
  final String? creatorSurname;

  /// Fills what this book doesn't have from another record of the same book,
  /// e.g. the number of pages from NDL Search for a book found in openBD
  NDLSearchResult mergedWith(NDLSearchResult other) {
    // openBD titles can already have the volume, e.g. "One piece 巻1"
    final otherSubtitle = other.subtitle;
    final addSubtitle = subtitle == null &&
        otherSubtitle != null &&
        !title.contains(otherSubtitle);

    return NDLSearchResult(
      title: title,
      subtitle: addSubtitle ? otherSubtitle : subtitle,
      authors: authors.isNotEmpty ? authors : other.authors,
      publisher: publisher ?? other.publisher,
      publicationYear: publicationYear ?? other.publicationYear,
      pages: pages ?? other.pages,
      coverUrl: coverUrl ?? other.coverUrl,
      isbn: isbn ?? other.isbn,
      series: series ?? other.series,
      titleReading: titleReading ?? other.titleReading,
      authorReading: authorReading ?? other.authorReading,
      // a day is better than a month
      publicationDate:
          (other.publicationDate?.length ?? 0) > (publicationDate?.length ?? 0)
              ? other.publicationDate
              : publicationDate,
      description: description ?? other.description,
      isManga: isManga || other.isManga,
      volume: volume ?? other.volume,
      edition: edition ?? other.edition,
      hasSubtitle: hasSubtitle || other.hasSubtitle,
      creatorKeys: creatorKeys.isNotEmpty ? creatorKeys : other.creatorKeys,
      creatorReadings:
          creatorReadings.isNotEmpty ? creatorReadings : other.creatorReadings,
      creatorSurname: creatorSurname ?? other.creatorSurname,
    );
  }

  factory NDLSearchResult.fromXml(XmlElement item, {String? isbn}) {
    String? text(String name, String namespace) {
      final element = _first(item.findElements(name, namespaceUri: namespace));
      if (element == null) return null;
      final value = element.innerText.trim();
      return value.isNotEmpty ? value : null;
    }

    // subtitles are part of the title, e.g. "Title : Subtitle"
    final fullTitle = text('title', _dcNamespace) ?? '';
    final separator = fullTitle.indexOf(' : ');
    final title =
        separator == -1 ? fullTitle : fullTitle.substring(0, separator).trim();
    final volume = text('volume', _dcndlNamespace);
    final date = text('date', _dcNamespace);
    final issued = text('issued', _dctermsNamespace);
    final subtitleParts = [
      if (separator != -1) fullTitle.substring(separator + 3).trim(),
      // e.g. "巻1" for a volume of a manga
      volume,
    ].whereType<String>().where((e) => e.isNotEmpty);

    final year = RegExp(r'\d{4}').firstMatch(
      date ?? issued ?? '',
    );
    final pages = RegExp(r'(\d+)\s*p').firstMatch(
      text('extent', _dcNamespace) ?? '',
    );

    final creators = item
        .findElements('creator', namespaceUri: _dcNamespace)
        .map((e) => e.innerText.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final authors =
        creators.map(formatNDLCreator).where((e) => e.isNotEmpty).toList();
    return NDLSearchResult(
      title: title,
      subtitle: subtitleParts.isNotEmpty ? subtitleParts.join(' ') : null,
      volume: volume,
      edition: text('edition', _dcndlNamespace),
      hasSubtitle: separator != -1,
      creatorKeys: authors.map(withoutRole).where((e) => e.isNotEmpty).toList(),
      creatorReadings: _creatorReadings(item, creators.length),
      creatorSurname:
          creators.isNotEmpty ? creators.first.split(',').first.trim() : null,
      authors: authors,
      publisher: text('publisher', _dcNamespace),
      publicationYear: year != null ? int.parse(year.group(0)!) : null,
      pages: pages != null ? int.tryParse(pages.group(1)!) : null,
      isbn: isbn,
      series: formatLabel(text('seriesTitle', _dcndlNamespace)),
      titleReading: formatTitleReading(
        text('titleTranscription', _dcndlNamespace),
      ),
      authorReading: formatAuthorReading(
        text('creatorTranscription', _dcndlNamespace),
      ),
      publicationDate: formatPublicationDate(
        issued ?? date,
      ),
      isManga: item
              .findElements('genre', namespaceUri: _dcndlNamespace)
              .any((e) => e.innerText.contains('漫画')) ||
          item
              .findElements('subject', namespaceUri: _dcNamespace)
              .any((e) => e.innerText.trim().startsWith('726.1')),
    );
  }
}

/// "文春文庫 ; よ-31-1" to "文春文庫" (without the number in the series)
String? formatLabel(String? label) {
  if (label == null) return null;

  final separator = label.indexOf(';');
  final result =
      (separator == -1 ? label : label.substring(0, separator)).trim();
  return result.isNotEmpty ? result : null;
}

/// "トキ ノ ニジ : サブタイトル" to "トキ ノ ニジ" (the reading of the title
/// without the subtitle). Spaces are kept for titles like "The Road".
String? formatTitleReading(String? reading) {
  if (reading == null) return null;

  final separator = reading.indexOf(' : ');
  final title = separator == -1 ? reading : reading.substring(0, separator);
  final result = title.replaceAll(RegExp(r'[\s\u3000]+'), ' ').trim();

  return result.isNotEmpty ? result : null;
}

/// "オダ, エイイチロウ, 1975-" or "ヨシナガ，ナオ" to "オダエイイチロウ"
String? formatAuthorReading(String? reading) {
  if (reading == null) return null;

  final result = formatNDLCreator(reading.replaceAll('，', ','))
      .replaceAll(RegExp(r'[\s\u3000]'), '');

  return result.isNotEmpty ? result : null;
}

/// NDL Search "2024.10" or "2024.10.5", openBD "202410" or "20240105"
/// to "2024-10" or "2024-10-05"
String? formatPublicationDate(String? date) {
  if (date == null) return null;

  // openBD "20241015", "202410" or "20241000" without a day
  final compact = RegExp(r'^(\d{4})(\d{2})?(\d{2})?$').firstMatch(date.trim());
  // NDL Search "2024.10.5", or "2001.12-2002.3" for a range
  final match = compact ??
      RegExp(r'(\d{4})(?:([.\-/])(\d{1,2})(?:\2(\d{1,2}))?)?(?!\d)')
          .firstMatch(date);
  if (match == null) return null;

  String pad(String part) => part.padLeft(2, '0');

  final month = compact != null ? match.group(2) : match.group(3);
  final day = compact != null ? match.group(3) : match.group(4);
  final hasMonth =
      month != null && int.parse(month) >= 1 && int.parse(month) <= 12;
  final hasDay =
      hasMonth && day != null && int.parse(day) >= 1 && int.parse(day) <= 31;

  return [
    match.group(1)!,
    if (hasMonth) pad(month),
    if (hasDay) pad(day),
  ].join('-');
}

// a role after a space: "宮田繁幸 述", "山田鐘人 原作", "山田 [ほか]"
// (not the end of a name like 遠藤周作 or 幸田文)
final _role = RegExp(
  r'(?:[\s\u3000]+(?:著|編|訳|述|作|画|文|絵|監修|編著|原作|漫画|作画|原案|'
  r'イラスト|翻訳|監訳|共著|編集|ほか|他|\[ほか\]))+$',
);

// the readings of the creators in the same order, or none when some are
// missing and they can't be told apart
List<String> _creatorReadings(XmlElement item, int creators) {
  final readings = item
      .findElements('creatorTranscription', namespaceUri: _dcndlNamespace)
      .map((e) => formatAuthorReading(e.innerText.trim()))
      .toList();
  if (readings.length != creators || readings.contains(null)) return const [];
  return readings.whereType<String>().toList();
}

/// "宮田繁幸 述" or "山田鐘人 原作" to the name alone
String withoutRole(String creator) {
  final name = creator.replaceFirst(_role, '').trim();
  return name.isNotEmpty ? name : creator.trim();
}

/// Converts an NDL authority heading like "夏目, 漱石, 1867-1916"
/// or "Smith, John, 1950-" to "夏目漱石" or "John Smith".
String formatNDLCreator(String creator) {
  final parts = creator
      .split(',')
      .map((e) => e.trim())
      // drop the years of birth and death
      .where((e) => e.isNotEmpty && !RegExp(r'\d').hasMatch(e))
      .toList();

  if (parts.length != 2) return parts.join(' ');

  final isCJK = RegExp(r'[぀-ヿ㐀-鿿가-힯]').hasMatch(parts.join());

  return isCJK ? '${parts[0]}${parts[1]}' : '${parts[1]} ${parts[0]}';
}
