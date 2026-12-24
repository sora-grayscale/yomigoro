import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/book_from_backup_v3.dart';

class Book {
  int? id;
  String title;
  String? subtitle;
  String author;
  String? description;
  BookStatus status;
  bool favourite;
  bool deleted;
  int? rating;
  int? pages;
  String? publisher;
  int? publicationYear;
  int? originalPublicationYear;
  String? isbn;
  String? olWorkId;
  String? olEditionId;
  String? language;
  String? tags;
  String? myReview;
  String? notes;
  Uint8List? cover; // Not used since 2.2.0
  String? blurHash;
  BookFormat bookFormat;
  bool hasCover;
  List<Reading> readings;
  DateTime dateAdded;
  DateTime dateModified;

  // Openreads JA: the readings (kana) of the title and the author for
  // sorting in 五十音 order and searching with hiragana, the label
  // (e.g. "ジャンプ・コミックス") and the release date ("2024-04-15",
  // "2024-04" or "2024"). Openreads ignores them in backups.
  String? titleReading;
  String? authorReading;
  String? label;
  String? publicationDate;

  // Openreads JA: the codes libraries gave the book ("ndc:913.6;ndlc:KH971"),
  // empty when none were found, and the category chosen by hand. The one
  // shown is [categoryOf].
  String? classification;
  String? category;

  // Openreads JA: the series and volume set by hand, preferred over the
  // ones found in the title. Set them on a new copy only (see [withSeries]),
  // [seriesInfo] doesn't change once it's read.
  String? seriesName;
  double? seriesVolume;

  // Openreads JA: the page being read now
  int? currentPage;

  // Openreads JA: shown at the top of the lists
  bool pinned;

  // the series and volume found in the title, e.g. "One piece 巻1"
  late final SeriesInfo seriesInfo = withManualSeries(
    parseSeriesInfo(title: title, subtitle: subtitle, author: author),
    author: author,
    name: seriesName,
    volume: seriesVolume,
  );

  /// A copy of the book with the series set by hand, null for the one
  /// found in the title
  Book withSeries({required String? name, required double? volume}) {
    final book = copyWith();
    final trimmed = name?.trim();
    book.seriesName = trimmed != null && trimmed.isNotEmpty ? trimmed : null;
    book.seriesVolume = volume;
    return book;
  }

  Book({
    this.id,
    required this.title,
    required this.author,
    required this.status,
    this.subtitle,
    this.description,
    this.favourite = false,
    this.deleted = false,
    this.rating,
    this.pages,
    this.publisher,
    this.publicationYear,
    this.originalPublicationYear,
    this.isbn,
    this.olWorkId,
    this.olEditionId,
    this.language,
    this.tags,
    this.myReview,
    this.notes,
    this.cover,
    this.blurHash,
    this.bookFormat = BookFormat.paperback,
    this.hasCover = false,
    required this.readings,
    required this.dateAdded,
    required this.dateModified,
    this.titleReading,
    this.authorReading,
    this.label,
    this.publicationDate,
    this.classification,
    this.category,
    this.seriesName,
    this.seriesVolume,
    this.currentPage,
    this.pinned = false,
  });

  factory Book.empty({
    BookStatus status = BookStatus.read,
    BookFormat bookFormat = BookFormat.paperback,
  }) {
    final newBookDate = DateTime.now();

    return Book(
      id: null,
      title: '',
      author: '',
      status: status,
      favourite: false,
      deleted: false,
      bookFormat: bookFormat,
      hasCover: false,
      readings: List<Reading>.empty(growable: true),
      tags: null,
      dateAdded: newBookDate,
      dateModified: newBookDate,
    );
  }

  factory Book.fromJSON(Map<String, dynamic> json) {
    return Book(
      id: json['id'],
      title: json['title'],
      subtitle: json['subtitle'],
      author: json['author'],
      description: json['description'],
      status: parseBookStatus(json['status']),
      rating: json['rating'],
      favourite: (json['favourite'] == 1) ? true : false,
      hasCover: (json['has_cover'] == 1) ? true : false,
      deleted: (json['deleted'] == 1) ? true : false,
      pages: json['pages'],
      publisher: json['publisher'],
      publicationYear: json['publication_year'],
      originalPublicationYear: json['original_publication_year'],
      isbn: json['isbn'],
      olWorkId: json.containsKey('ol_work_id')
          ? json['ol_work_id']
          : parseOLWorkId(json['olid']),
      olEditionId: json.containsKey('ol_edition_id')
          ? json['ol_edition_id']
          : parseOLEditionId(json['olid']),
      language: json['language'],
      tags: json['tags'],
      myReview: json['my_review'],
      notes: json['notes'],
      cover: json['cover'] != null
          ? Uint8List.fromList(json['cover'].cast<int>().toList())
          : null,
      blurHash: json['blur_hash'],
      bookFormat: json['book_type'] == 'audiobook'
          ? BookFormat.audiobook
          : json['book_type'] == 'ebook'
              ? BookFormat.ebook
              : json['book_type'] == 'hardcover'
                  ? BookFormat.hardcover
                  : json['book_type'] == 'paperback'
                      ? BookFormat.paperback
                      : BookFormat.paperback,
      readings: _sortReadings(_parseReadingsFromJson(json)),
      dateAdded: json['date_added'] != null
          ? DateTime.parse(json['date_added'])
          : DateTime.now(),
      dateModified: json['date_modified'] != null
          ? DateTime.parse(json['date_modified'])
          : DateTime.now(),
      titleReading: json['title_reading'],
      authorReading: json['author_reading'],
      label: json['label'],
      publicationDate: json['publication_date'],
      classification: json['classification'],
      category: json['category'],
      seriesName: json['series_name'],
      // an int in JSON backups
      seriesVolume: (json['series_volume'] as num?)?.toDouble(),
      currentPage: (json['current_page'] as num?)?.toInt(),
      pinned: json['pinned'] == 1,
    );
  }

  Book copyWith({
    int? id,
    String? title,
    String? author,
    BookStatus? status,
    String? subtitle,
    String? description,
    bool? favourite,
    bool? deleted,
    int? rating,
    int? pages,
    String? publisher,
    int? publicationYear,
    int? originalPublicationYear,
    String? isbn,
    String? olWorkId,
    String? olEditionId,
    String? language,
    String? tags,
    String? myReview,
    String? notes,
    Uint8List? cover,
    String? blurHash,
    BookFormat? bookFormat,
    bool? hasCover,
    List<Reading>? readings,
    DateTime? dateAdded,
    DateTime? dateModified,
    String? titleReading,
    String? authorReading,
    String? label,
    String? publicationDate,
    String? classification,
    String? category,
    String? seriesName,
    double? seriesVolume,
    int? currentPage,
    bool? pinned,
  }) {
    return Book(
      id: this.id ?? id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      author: author ?? this.author,
      status: status ?? this.status,
      description: description ?? this.description,
      favourite: favourite ?? this.favourite,
      deleted: deleted ?? this.deleted,
      rating: rating ?? this.rating,
      pages: pages ?? this.pages,
      publisher: publisher ?? this.publisher,
      publicationYear: publicationYear ?? this.publicationYear,
      originalPublicationYear:
          originalPublicationYear ?? this.originalPublicationYear,
      isbn: isbn ?? this.isbn,
      olWorkId: olWorkId ?? this.olWorkId,
      olEditionId: olEditionId ?? this.olEditionId,
      language: language ?? this.language,
      tags: tags ?? this.tags,
      myReview: myReview ?? this.myReview,
      notes: notes ?? this.notes,
      cover: cover ?? this.cover,
      blurHash: blurHash ?? this.blurHash,
      bookFormat: bookFormat ?? this.bookFormat,
      hasCover: hasCover ?? this.hasCover,
      readings: readings ?? this.readings,
      dateAdded: dateAdded ?? this.dateAdded,
      dateModified: dateModified ?? this.dateModified,
      titleReading: titleReading ?? this.titleReading,
      authorReading: authorReading ?? this.authorReading,
      label: label ?? this.label,
      publicationDate: publicationDate ?? this.publicationDate,
      classification: classification ?? this.classification,
      category: category ?? this.category,
      seriesName: seriesName ?? this.seriesName,
      seriesVolume: seriesVolume ?? this.seriesVolume,
      currentPage: currentPage ?? this.currentPage,
      pinned: pinned ?? this.pinned,
    );
  }

  Book copyWithNullCover() {
    return Book(
      id: id,
      title: title,
      subtitle: subtitle,
      author: author,
      status: status,
      description: description,
      favourite: favourite,
      deleted: deleted,
      rating: rating,
      pages: pages,
      publisher: publisher,
      publicationYear: publicationYear,
      originalPublicationYear: originalPublicationYear,
      isbn: isbn,
      olWorkId: olWorkId,
      olEditionId: olEditionId,
      language: language,
      tags: tags,
      myReview: myReview,
      notes: notes,
      cover: null,
      blurHash: blurHash,
      bookFormat: bookFormat,
      hasCover: hasCover,
      readings: readings,
      dateAdded: dateAdded,
      dateModified: dateModified,
      titleReading: titleReading,
      authorReading: authorReading,
      label: label,
      publicationDate: publicationDate,
      classification: classification,
      category: category,
      seriesName: seriesName,
      seriesVolume: seriesVolume,
      currentPage: currentPage,
      pinned: pinned,
    );
  }

  factory Book.fromBookFromBackupV3(
      BookFromBackupV3 oldBook, String? blurHash) {
    return Book(
      title: oldBook.bookTitle ?? '',
      author: oldBook.bookAuthor ?? '',
      status: oldBook.bookStatus == 'not_finished'
          ? BookStatus.unfinished
          : oldBook.bookStatus == 'to_read'
              ? BookStatus.forLater
              : oldBook.bookStatus == 'in_progress'
                  ? BookStatus.inProgress
                  : BookStatus.read,
      rating: oldBook.bookRating != null
          ? (oldBook.bookRating! * 10).toInt()
          : null,
      favourite: oldBook.bookIsFav == 1,
      deleted: oldBook.bookIsDeleted == 1,
      pages: oldBook.bookNumberOfPages,
      publisher: oldBook.bookPublisher,
      publicationYear: oldBook.bookPublishYear,
      isbn: oldBook.bookISBN13 ?? oldBook.bookISBN10,
      olWorkId: parseOLWorkId(oldBook.bookOLID),
      olEditionId: parseOLEditionId(oldBook.bookOLID),
      tags: oldBook.bookTags != null && oldBook.bookTags != 'null'
          ? jsonDecode(oldBook.bookTags!).join('|||||')
          : null, //TODO: improve saving tags
      notes: oldBook.bookNotes,
      cover: oldBook.bookCoverImg,
      blurHash: blurHash,
      bookFormat: BookFormat.paperback,
      hasCover: false,
      readings: (oldBook.bookStartDate == null ||
                  oldBook.bookStartDate == "null" ||
                  oldBook.bookStartDate == "none") &&
              (oldBook.bookFinishDate == null ||
                  oldBook.bookFinishDate == "null" ||
                  oldBook.bookFinishDate == "none")
          ? List<Reading>.empty(growable: true)
          : [
              Reading(
                  startDate: oldBook.bookStartDate != null &&
                          oldBook.bookStartDate != 'none' &&
                          oldBook.bookStartDate != 'null'
                      ? DateTime.fromMillisecondsSinceEpoch(
                          int.parse(oldBook.bookStartDate!))
                      : null,
                  finishDate: oldBook.bookFinishDate != null &&
                          oldBook.bookFinishDate != 'none' &&
                          oldBook.bookFinishDate != 'null'
                      ? DateTime.fromMillisecondsSinceEpoch(
                          int.parse(oldBook.bookFinishDate!))
                      : null)
            ],
      dateAdded: DateTime.now(),
      dateModified: DateTime.now(),
    );
  }

  Map<String, dynamic> toJSON() {
    return {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'author': author,
      'description': description,
      'status': status.value,
      'rating': rating,
      'favourite': favourite ? 1 : 0,
      'deleted': deleted ? 1 : 0,
      'pages': pages,
      'publisher': publisher,
      'publication_year': publicationYear,
      'original_publication_year': originalPublicationYear,
      'isbn': isbn,
      'ol_work_id': olWorkId,
      'ol_edition_id': olEditionId,
      'language': language,
      'tags': tags,
      'my_review': myReview,
      'notes': notes,
      'blur_hash': blurHash,
      'has_cover': hasCover ? 1 : 0,
      'book_type': bookFormat == BookFormat.audiobook
          ? 'audiobook'
          : bookFormat == BookFormat.ebook
              ? 'ebook'
              : bookFormat == BookFormat.hardcover
                  ? 'hardcover'
                  : bookFormat == BookFormat.paperback
                      ? 'paperback'
                      : 'paperback',
      'readings': readings.map((reading) => reading.toString()).join(';'),
      'date_added': dateAdded.toIso8601String(),
      'date_modified': dateModified.toIso8601String(),
      'title_reading': titleReading,
      'author_reading': authorReading,
      'label': label,
      'publication_date': publicationDate,
      'classification': classification,
      'category': category,
      'series_name': seriesName,
      'series_volume': seriesVolume,
      'current_page': currentPage,
      'pinned': pinned ? 1 : 0,
    };
  }

  static String? parseOLWorkId(String? olid) => _parseOLID(olid, 'W');

  static String? parseOLEditionId(String? olid) => _parseOLID(olid, 'M');

  // accepts OL123W as well as /works/OL123W or a whole URL with a title
  static String? _parseOLID(String? olid, String type) {
    if (olid == null) return null;

    return RegExp('OL[0-9]+$type').firstMatch(olid.toUpperCase())?.group(0);
  }

  File? getCoverFile() {
    final fileExists =
        File('${appDocumentsDirectory.path}/$id.jpg').existsSync();

    if (fileExists) {
      return File('${appDocumentsDirectory.path}/$id.jpg');
    } else {
      return null;
    }
  }

  Uint8List? getCoverBytes() {
    final fileExists =
        File('${appDocumentsDirectory.path}/$id.jpg').existsSync();

    if (fileExists) {
      return File('${appDocumentsDirectory.path}/$id.jpg').readAsBytesSync();
    } else {
      return null;
    }
  }

  static List<Reading> _parseReadingsFromJson(Map<String, dynamic> json) {
    if (json['readings'] != null) {
      final splittedReadings = json['readings'].split(';');

      if (splittedReadings.isNotEmpty) {
        return List<Reading>.from(
          splittedReadings.map((e) {
            final reading = Reading.fromString(e);

            if (reading.startDate == null &&
                reading.finishDate == null &&
                reading.customReadingTime == null) {
              return null;
            } else {
              return reading;
            }
          }).where((reading) => reading != null),
        );
      } else {
        return List<Reading>.empty(growable: true);
      }
    } else if (json['start_date'] != null || json['finish_date'] != null) {
      return [
        Reading(
            startDate: json['start_date'] != null
                ? DateTime.parse(json['start_date'])
                : null,
            finishDate: json['finish_date'] != null
                ? DateTime.parse(json['finish_date'])
                : null)
      ];
    } else {
      return List<Reading>.empty(growable: true);
    }
  }

  // order readings
  // first order the ones with only start date - first newest
  // after them order ones with finish date - first newest
  static List<Reading> _sortReadings(List<Reading> readings) {
    final sortedReadings = readings;

    sortedReadings.sort((a, b) {
      if (a.finishDate == null && b.finishDate != null) {
        return -1;
      } else if (a.finishDate != null && b.finishDate == null) {
        return 1;
      } else if (a.finishDate != null && b.finishDate != null) {
        return b.finishDate!.compareTo(a.finishDate!);
      } else if (a.startDate == null && b.startDate != null) {
        return 1;
      } else if (a.startDate != null && b.startDate == null) {
        return -1;
      } else if (a.startDate != null && b.startDate != null) {
        return b.startDate!.compareTo(a.startDate!);
      } else {
        return 0;
      }
    });

    return sortedReadings;
  }
}
