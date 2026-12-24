import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/reading.dart';

/// A card is too new for this version of the app
class CardTooNewException implements Exception {}

/// A file that isn't a reading card, or a broken one
class CardFormatException implements Exception {}

// cards come from other people, so they are checked and cut
const maxCardBytes = 1024 * 1024;
const maxCardBooks = 5000;
const maxCardWorks = 2000;
const _maxText = 300;
const _maxName = 50;

/// A book on a reading card, without notes, reviews or covers
class CardBook {
  CardBook({
    required this.title,
    this.subtitle,
    required this.author,
    this.isbn,
    this.seriesName,
    this.seriesVolume,
    required this.status,
    this.wanted = false,
    this.rating,
    this.favourite = false,
    this.manga = false,
    this.pages,
    this.currentPage,
    this.startDate,
    this.finishDate,
    this.finishCount = 0,
  });

  final String title;
  final String? subtitle;
  final String author;
  final String? isbn;
  final String? seriesName;
  final double? seriesVolume;
  final BookStatus status;
  final bool wanted;

  /// 0–50, as in [Book.rating]
  final int? rating;
  final bool favourite;
  final bool manga;
  final int? pages;
  final int? currentPage;

  /// The dates of the latest reading, as dates without a time
  final DateTime? startDate;
  final DateTime? finishDate;

  /// How many times the book was finished
  final int finishCount;

  factory CardBook.fromBook(Book book) {
    final latest = _latestReading(book.readings);
    return CardBook(
      title: book.title,
      subtitle: _orNull(book.subtitle),
      author: book.author,
      isbn: _orNull(book.isbn),
      seriesName: book.seriesName,
      seriesVolume: book.seriesVolume,
      status: book.status,
      wanted: hasTag(book, wantTag),
      rating: book.rating != null && book.rating! > 0 ? book.rating : null,
      favourite: book.favourite,
      manga: hasTag(book, mangaTag),
      pages: book.pages,
      currentPage: book.currentPage,
      startDate: _dateOnly(latest?.startDate),
      finishDate: _dateOnly(latest?.finishDate),
      finishCount: book.readings.where((e) => e.finishDate != null).length,
    );
  }

  /// A book that isn't in the database, e.g. to use the series of it
  late final Book book = Book(
    title: title,
    subtitle: subtitle,
    author: author,
    isbn: isbn,
    seriesName: seriesName,
    seriesVolume: seriesVolume,
    status: status,
    rating: rating,
    favourite: favourite,
    pages: pages,
    currentPage: currentPage,
    tags: joinTags([if (wanted) wantTag, if (manga) mangaTag]),
    readings: [
      if (startDate != null || finishDate != null)
        Reading(startDate: startDate, finishDate: finishDate),
    ],
    dateAdded: DateTime(2000),
    dateModified: DateTime(2000),
  );

  Map<String, dynamic> toJson() => {
        't': title,
        if (subtitle != null) 'st': subtitle,
        'a': author,
        if (isbn != null) 'i': isbn,
        if (seriesName != null) 'sn': seriesName,
        if (seriesVolume != null) 'sv': seriesVolume,
        's': _statusCodes[status],
        if (wanted) 'w': true,
        if (rating != null) 'r': rating,
        if (favourite) 'f': true,
        if (manga) 'm': true,
        if (pages != null) 'p': pages,
        if (currentPage != null) 'cp': currentPage,
        if (startDate != null) 'sd': _formatDate(startDate!),
        if (finishDate != null) 'fd': _formatDate(finishDate!),
        if (finishCount > 0) 'n': finishCount,
      };

  /// null for an entry that isn't a book
  static CardBook? fromJson(Object? json) {
    if (json is! Map) return null;

    final title = _text(json['t'], _maxText);
    final status = _statusOf(json['s']);
    if (title == null || title.isEmpty || status == null) return null;

    final volume = json['sv'];
    return CardBook(
      title: title,
      subtitle: _text(json['st'], _maxText),
      author: _text(json['a'], _maxText) ?? '',
      // only an ISBN, it's put in a URL to download the cover
      isbn: _isbn(json['i']),
      seriesName: _text(json['sn'], _maxText),
      seriesVolume:
          volume is num && volume.isFinite && volume >= 0 && volume < 100000
              ? volume.toDouble()
              : null,
      status: status,
      wanted: json['w'] == true,
      rating: _int(json['r'], 1, 50),
      favourite: json['f'] == true,
      manga: json['m'] == true,
      pages: _int(json['p'], 1, 100000),
      currentPage: _int(json['cp'], 0, 100000),
      startDate: _parseDate(json['sd']),
      finishDate: _parseDate(json['fd']),
      finishCount: _int(json['n'], 0, 1000) ?? 0,
    );
  }
}

/// The days a friend read or watched something on, as they told of them:
/// how many in a row up to the last, never which ones or of what
class SharedStreak {
  const SharedStreak(this.days, this.last);

  /// One that ended longer ago isn't sent
  static const lately = 7;

  /// Up to [last]
  final int days;

  /// At midnight, as the friend's calendar has it
  final DateTime last;

  int _ago(DateTime now) => DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(last.year, last.month, last.day))
      .inDays;

  // a friend can be a day ahead, across the date line
  bool _within(DateTime now, int days) => _ago(now) >= -1 && _ago(now) <= days;

  /// Whether it may still go on, by the rule of mine: an old card tells
  /// nothing of today
  bool goesOn(DateTime now) => days >= 2 && _within(now, 3);

  bool inLastWeek(DateTime now) => _within(now, lately - 1);

  bool isToday(DateTime now) => _within(now, 0);

  Map<String, dynamic> toJson() =>
      {'d': days, 'l': ReadingLogEntry.dayKey(last)};

  static SharedStreak? fromJson(Object? json) {
    if (json is! Map) return null;
    final days = _int(json['d'], 1, 100000);
    final last = ReadingLogEntry.parseDay(json['l']);
    return days == null || last == null ? null : SharedStreak(days, last);
  }
}

/// What one person shares with friends: who they are and their books
class ReadingCard {
  ReadingCard({
    required this.fromId,
    required this.fromName,
    required this.updatedAt,
    required this.books,
    this.works = const [],
    this.streak,
  });

  static const format = 'openreads-ja-card';
  static const version = 1;
  static const fileExtension = 'orcard';

  /// A random id of the sender, made once on their phone
  final String fromId;
  final String fromName;
  final DateTime updatedAt;
  final List<CardBook> books;

  /// Films and series, when chosen to be shared. Older versions of the app
  /// don't know of them and skip them.
  final List<SharedWork> works;

  /// When chosen to be shared. Older versions skip it.
  final SharedStreak? streak;

  ReadingCard at(DateTime updatedAt) => ReadingCard(
        fromId: fromId,
        fromName: fromName,
        updatedAt: updatedAt,
        books: books,
        works: works,
        streak: streak,
      );

  Map<String, dynamic> toJson() => {
        'format': format,
        'v': version,
        'from': {'id': fromId, 'name': fromName},
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'books': [for (final book in books) book.toJson()],
        // without any the card is the same as before there were works
        if (works.isNotEmpty)
          'works': [for (final work in works) _workToJson(work)],
        if (streak != null) 'streak': streak!.toJson(),
      };

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  /// A card from a file, plain or gzipped JSON
  static ReadingCard decode(List<int> bytes) {
    if (bytes.length > maxCardBytes) throw CardFormatException();

    Object? json;
    try {
      var data = bytes;
      if (data.length > 2 && data[0] == 0x1f && data[1] == 0x8b) {
        data = _gunzip(data, maxCardBytes * 4);
      }
      json = jsonDecode(utf8.decode(data));
    } on CardFormatException {
      rethrow;
    } catch (_) {
      throw CardFormatException();
    }
    return fromJson(json);
  }

  static ReadingCard fromJson(Object? json) {
    if (json is! Map || json['format'] != format) throw CardFormatException();

    final version = json['v'];
    if (version is! int || version < 1) throw CardFormatException();
    if (version > ReadingCard.version) throw CardTooNewException();

    final from = json['from'];
    if (from is! Map) throw CardFormatException();
    final id = from['id'];
    if (id is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      throw CardFormatException();
    }
    final name = _text(from['name'], _maxName);

    final updated = json['updatedAt'];
    final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
    if (updatedAt == null) throw CardFormatException();

    final works = json['works'];
    final books = json['books'];
    if (books is! List || books.length > maxCardBooks) {
      throw CardFormatException();
    }

    return ReadingCard(
      fromId: id,
      fromName: name != null && name.isNotEmpty ? name : '?',
      updatedAt: updatedAt,
      books: books.map(CardBook.fromJson).whereType<CardBook>().toList(),
      works: works is List
          ? works
              .take(maxCardWorks)
              .map(_workFromJson)
              .whereType<SharedWork>()
              .toList()
          : const [],
      streak: SharedStreak.fromJson(json['streak']),
    );
  }
}

Map<String, dynamic> _workToJson(SharedWork work) => {
      't': work.title,
      'k': work.kind,
      if (work.year != null) 'y': work.year,
      if (work.wikidata != null) 'q': work.wikidata,
      if (work.viewed) 'v': true,
      if (work.date != null) 'd': work.date,
      if (work.rating != null) 'r': work.rating,
      if (work.wanted) 'w': true,
    };

/// null for an entry that isn't a work, or of a kind that isn't shared
SharedWork? _workFromJson(Object? json) {
  if (json is! Map) return null;
  final title = _text(json['t'], _maxText);
  final kind = json['k'];
  final viewed = json['v'] == true, wanted = json['w'] == true;
  if (title == null ||
      title.isEmpty ||
      kind is! String ||
      kind == diaryOther ||
      !diaryKinds.contains(kind) ||
      !viewed && !wanted) {
    return null;
  }
  final date = json['d'];
  return SharedWork(
    title: title,
    kind: kind,
    year: _int(json['y'], 1, 9999),
    // only an item, its poster is looked for with it
    wikidata: diaryItem(json['q']),
    viewed: viewed,
    date: viewed && date is String && validDiaryDate(date) ? date : null,
    rating: viewed ? _int(json['r'], 1, 50) : null,
    wanted: wanted,
  );
}

String? _isbn(Object? value) {
  final text = _text(value, 20);
  return text != null ? normalizeISBN(text) : null;
}

/// Gzipped bytes unpacked, but not more than [max] bytes, as a small
/// file can unpack to gigabytes
List<int> _gunzip(List<int> data, int max) {
  final sink = _CappedSink(max);
  final input = gzip.decoder.startChunkedConversion(sink);
  const slice = 4096;
  for (var start = 0; start < data.length; start += slice) {
    input.add(data.sublist(start, min(start + slice, data.length)));
  }
  input.close();
  return sink.bytes.takeBytes();
}

class _CappedSink implements Sink<List<int>> {
  _CappedSink(this.max);

  final int max;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    bytes.add(data);
    if (bytes.length > max) throw CardFormatException();
  }

  @override
  void close() {}
}

const _statusCodes = {
  BookStatus.read: 'r',
  BookStatus.inProgress: 'p',
  BookStatus.forLater: 'l',
  BookStatus.unfinished: 'u',
};

BookStatus? _statusOf(Object? code) {
  for (final entry in _statusCodes.entries) {
    if (entry.value == code) return entry.key;
  }
  return null;
}

// the reading finished last, or the one being read now
Reading? _latestReading(List<Reading> readings) {
  Reading? latest;
  DateTime? latestDate;
  for (final reading in readings) {
    final date = reading.finishDate ?? reading.startDate;
    if (date == null) continue;
    // a reading not finished yet is the latest one
    final current = reading.finishDate == null ? DateTime(9999) : date;
    if (latestDate == null || current.isAfter(latestDate)) {
      latest = reading;
      latestDate = current;
    }
  }
  return latest;
}

String? _orNull(String? text) => text != null && text.isNotEmpty ? text : null;

DateTime? _dateOnly(DateTime? date) =>
    date != null ? DateTime(date.year, date.month, date.day) : null;

String _formatDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime? _parseDate(Object? text) {
  if (text is! String) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) return null;
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime(int.parse(match.group(1)!), month, day);
}

String? _text(Object? value, int max) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  if (text.length <= max) return text;
  // not between the two halves of an emoji
  final end = text.codeUnitAt(max - 1) & 0xFC00 == 0xD800 ? max - 1 : max;
  return text.substring(0, end);
}

int? _int(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) return null;
  return value;
}
