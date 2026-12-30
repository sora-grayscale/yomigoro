import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:csv/csv.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/main.dart';

class CSVImportOpenreads {
  /// Whether there were books to bring
  static Future<bool> importCSVLegacyStorage(BuildContext context) async {
    try {
      final csvPath = await BackupGeneral.openFilePicker(
        context,
        allowedExtensions: ['.csv'],
      );
      if (csvPath == null) return false;

      final csvBytes = await File(csvPath).readAsBytes();

      // ignore: use_build_context_synchronously
      final books = await _parseCSV(context, csvBytes);
      final importedBooksIDs = await bookCubit.importAdditionalBooks(books);

      // ignore: use_build_context_synchronously
      BackupGeneral.showRestoreMissingCoversDialog(
        bookIDs: importedBooksIDs,
        context: context,
      );
      return true;
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
      return false;
    }
  }

  static Future<bool> importCSV(BuildContext context) async {
    try {
      final csvBytes = await BackupGeneral.pickCSVFileAndGetContent();
      if (csvBytes == null) return false;

      // ignore: use_build_context_synchronously
      final books = await _parseCSV(context, csvBytes);
      final importedBooksIDs = await bookCubit.importAdditionalBooks(books);

      // ignore: use_build_context_synchronously
      BackupGeneral.showRestoreMissingCoversDialog(
        bookIDs: importedBooksIDs,
        context: context,
      );
      return true;
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
      return false;
    }
  }

  static Future<List<Book>> _parseCSV(
    BuildContext context,
    Uint8List csvBytes,
  ) async {
    final books = List<Book>.empty(growable: true);

    final csvString = utf8.decode(csvBytes);
    final csv = _convertCSV(csvString);

    for (var i = 0; i < csv.length; i++) {
      // Skip first row with headers
      if (i == 0) continue;

      // ignore: use_build_context_synchronously
      final book = _parseBook(context, i, csv);

      if (book != null) {
        books.add(book);
      }
    }

    return books;
  }

  // Openreads exports use a comma delimiter and CRLF line endings, but files
  // re-saved by spreadsheet apps may use ';' and/or LF.
  static List<List<dynamic>> _convertCSV(String csvString) {
    // Excel's "CSV UTF-8" adds a BOM, which would hide the 'title' column
    if (csvString.startsWith('\uFEFF')) csvString = csvString.substring(1);

    final headerEnd = csvString.indexOf('\n');
    final header =
        headerEnd != -1 ? csvString.substring(0, headerEnd) : csvString;
    final delimiter = header.contains(';') && !header.contains(',') ? ';' : ',';

    // the decoder handles both CRLF and LF line endings
    return Csv(fieldDelimiter: delimiter, autoDetect: false).decode(csvString);
  }

  static Book? _parseBook(BuildContext context, int i, List<List> csv) {
    if (!context.mounted) return null;

    try {
      return Book(
        title: _getField(i, csv, 'title'),
        subtitle: _getField(i, csv, 'subtitle'),
        author: _getField(i, csv, 'author'),
        description: _getField(i, csv, 'description'),
        status: _getStatus(i, csv),
        favourite: _getBoolField(i, csv, 'favourite'),
        deleted: _getBoolField(i, csv, 'deleted'),
        rating: _getRating(i, csv),
        pages: _getPages(i, csv),
        publisher: _getPublisher(i, csv),
        publicationYear: _getPublicationYear(i, csv),
        originalPublicationYear: int.tryParse(
          _getOptionalField(i, csv, 'original_publication_year') ?? '',
        ),
        isbn: _getISBN(i, csv),
        // exports from before v10 have only olid, with a work or an edition
        olWorkId: Book.parseOLWorkId(
          _getOptionalField(i, csv, 'ol_work_id') ??
              _getOptionalField(i, csv, 'olid'),
        ),
        olEditionId: Book.parseOLEditionId(
          _getOptionalField(i, csv, 'ol_edition_id') ??
              _getOptionalField(i, csv, 'olid'),
        ),
        language: _getOptionalField(i, csv, 'language'),
        tags: _getTags(i, csv),
        myReview: _getField(i, csv, 'my_review'),
        notes: _getField(i, csv, 'notes'),
        bookFormat: _getBookFormat(i, csv),
        readings: _getReadingDates(i, csv),
        dateAdded: _getDate(i, csv, 'date_added') ?? DateTime.now(),
        dateModified: _getDate(i, csv, 'date_modified') ?? DateTime.now(),
        titleReading: _getOptionalField(i, csv, 'title_reading'),
        authorReading: _getOptionalField(i, csv, 'author_reading'),
        label: _getOptionalField(i, csv, 'label'),
        publicationDate: _getOptionalField(i, csv, 'publication_date'),
        seriesName: _getOptionalField(i, csv, 'series_name'),
        seriesVolume: double.tryParse(
          _getOptionalField(i, csv, 'series_volume') ?? '',
        ),
        currentPage: int.tryParse(
          _getOptionalField(i, csv, 'current_page') ?? '',
        ),
        pinned: _getOptionalField(i, csv, 'pinned') == '1',
        classification: _getOptionalField(i, csv, 'classification')
            ?.replaceFirst(RegExp(r'^-$'), ''),
        category: _getOptionalField(i, csv, 'category'),
      );
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());

      return null;
    }
  }

  // columns that older exports or Openreads itself don't have
  static String? _getOptionalField(
    int i,
    List<List<dynamic>> csv,
    String field,
  ) {
    final index = csv[0].indexOf(field);
    if (index == -1 || index >= csv[i].length) return null;

    final value = csv[i][index].toString();
    return value.isNotEmpty ? value : null;
  }

  static String? _getISBN(int i, List<List<dynamic>> csv) {
    final isbn = csv[i][csv[0].indexOf('isbn')].toString();

    if (isbn.isNotEmpty) {
      return isbn;
    } else {
      return null;
    }
  }

  static String? _getPublisher(int i, List<List<dynamic>> csv) {
    final publisherIndex = csv[0].indexOf('publisher');

    // exports from versions before the publisher field have no publisher column
    if (publisherIndex == -1) return null;

    final publisher = csv[i][publisherIndex].toString();

    return publisher.isNotEmpty ? publisher : null;
  }

  static String _getField(int i, List<List<dynamic>> csv, String field) {
    return csv[i][csv[0].indexOf(field)].toString();
  }

  static bool _getBoolField(int i, List<List<dynamic>> csv, String field) {
    return csv[i][csv[0].indexOf(field)].toString().toLowerCase() == 'true';
  }

  static List<Reading> _getReadingDates(
    int i,
    List<List<dynamic>> csv,
  ) {
    List<Reading> readingsList = List<Reading>.empty(growable: true);

    final index = csv[0].indexOf('readings');

    if (index == -1) {
      return readingsList;
    }

    final readingsListString = csv[i][index].toString();
    final List<String> readingStrings = readingsListString.split(';');

    if (readingStrings.isEmpty) {
      return readingsList;
    }

    readingsList = List<Reading>.from(
      readingStrings.map((e) {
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

    return readingsList;
  }

  static int? _getRating(int i, List<List<dynamic>> csv) {
    final rating = double.tryParse(
      csv[i][csv[0].indexOf('rating')].toString(),
    );

    if (rating == null) {
      return null;
    } else {
      return (rating * 2).round() * 5;
    }
  }

  static int? _getPages(int i, List<List<dynamic>> csv) {
    final pagesField = csv[i][csv[0].indexOf('pages')].toString();
    return pagesField.isNotEmpty ? int.tryParse(pagesField) : null;
  }

  static int? _getPublicationYear(int i, List<List<dynamic>> csv) {
    final publicationYearField =
        csv[i][csv[0].indexOf('publication_year')].toString();

    return publicationYearField.isNotEmpty
        ? int.tryParse(publicationYearField)
        : null;
  }

  static BookStatus _getStatus(int i, List<List<dynamic>> csv) {
    final statusField = csv[i][csv[0].indexOf('status')].toString();
    return statusField == 'in_progress'
        ? BookStatus.inProgress
        : statusField == 'planned'
            ? BookStatus.forLater
            : statusField == 'abandoned'
                ? BookStatus.unfinished
                : BookStatus.read;
  }

  static String? _getTags(int i, List<List<dynamic>> csv) {
    final bookselvesField = csv[i][csv[0].indexOf('tags')].toString();

    if (bookselvesField.isNotEmpty) {
      return bookselvesField;
    } else {
      return null;
    }
  }

  static DateTime? _getDate(int i, List<List<dynamic>> csv, String field) {
    final dateReadField = csv[i][csv[0].indexOf(field)].toString();
    DateTime? dateRead;

    if (dateReadField.isNotEmpty) {
      try {
        dateRead = DateTime.parse(dateReadField);
      } catch (e) {
        dateRead = null;
      }
    }

    return dateRead;
  }

  static BookFormat _getBookFormat(int i, List<List<dynamic>> csv) {
    final bookFormat = csv[i][csv[0].indexOf('book_format')].toString();

    if (bookFormat == 'paperback') {
      return BookFormat.paperback;
    } else if (bookFormat == 'hardcover') {
      return BookFormat.hardcover;
    } else if (bookFormat == 'ebook') {
      return BookFormat.ebook;
    } else if (bookFormat == 'audiobook') {
      return BookFormat.audiobook;
    } else {
      return BookFormat.paperback;
    }
  }
}
