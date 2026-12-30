import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/database/database_provider.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:sqflite/sqflite.dart';

class _SearchAddChanged implements Exception {}

class DatabaseController {
  DatabaseController([DatabaseProvider? provider])
      : dbClient = provider ?? DatabaseProvider.dbProvider;

  final DatabaseProvider dbClient;

  Future<int> createBook(Book book) async {
    final db = await dbClient.db;

    return db.insert("booksTable", book.toJSON());
  }

  Future<List<Book>> getAllNotDeletedBooks({List<String>? columns}) async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      columns: columns,
      where: 'deleted = 0',
    );

    return result.isNotEmpty
        ? result.map((item) => Book.fromJSON(item)).toList()
        : [];
  }

  Future<List<Book>> getAllBooks({List<String>? columns}) async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      columns: columns,
    );

    return result.isNotEmpty
        ? result.map((item) => Book.fromJSON(item)).toList()
        : [];
  }

  Future<List<Book>> getBooks({
    List<String>? columns,
    required int status,
  }) async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      columns: columns,
      where: 'status = ? AND deleted = 0',
      whereArgs: [status],
    );

    return result.isNotEmpty
        ? result.map((item) => Book.fromJSON(item)).toList()
        : [];
  }

  Future<List<Book>> searchBooks({
    List<String>? columns,
    required String query,
  }) async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      columns: columns,
      where: 'deleted = 0',
    );

    // filtered here as SQLite can't ignore accents
    final normalizedQuery = normalizeForSearch(query);

    // e.g. "ひがしの" finds "東野圭吾" with the reading "ヒガシノケイゴ"
    final foldedQuery = kanaFold(normalizedQuery);

    return result
        .map((item) => Book.fromJSON(item))
        .where((book) => [
              book.title,
              book.subtitle ?? '',
              book.author,
              book.titleReading ?? '',
              book.authorReading ?? '',
            ].any((value) =>
                kanaFold(normalizeForSearch(value)).contains(foldedQuery)))
        .toList();
  }

  Future<int> countBooks({
    List<String>? columns,
    required int status,
  }) async {
    final db = await dbClient.db;

    final count = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM booksTable WHERE status = $status AND deleted = 0',
    ));

    return count ?? 0;
  }

  // Late catalog replies may only fill missing fields of the original
  // edition. Do not replace user edits or revive a book after undo.
  Future<bool> fillSearchDetails(Book saved, Book enriched) async {
    if (saved.isbn == null || saved.isbn != enriched.isbn) return false;
    final before = saved.toJSON();
    final after = enriched.toJSON();
    const fields = [
      'subtitle',
      'pages',
      'publisher',
      'publication_year',
      'description',
      'title_reading',
      'author_reading',
      'label',
      'publication_date',
      'classification'
    ];
    final keys = fields
        .where((key) => before[key] == null && after[key] != null)
        .toList();
    if (keys.isEmpty) return false;
    final db = await dbClient.db;
    final assignments =
        keys.map((key) => '$key = COALESCE($key, ?)').join(', ');
    final count = await db.rawUpdate(
        'UPDATE booksTable SET $assignments WHERE id = ? AND isbn = ? AND deleted = 0 '
        'AND date_added = ? AND date_modified = ? AND title = ? AND author = ?',
        [
          for (final key in keys) after[key],
          saved.id,
          saved.isbn,
          before['date_added'],
          before['date_modified'],
          saved.title,
          saved.author
        ]);
    return count == 1;
  }

  Future<bool> undoSearchAdd(Book saved) => undoSearchBatch([saved]);

  // Roll back the entire undo if even one book has since been edited.
  Future<bool> undoSearchBatch(List<Book> books) async {
    if (books.isEmpty) return false;
    final db = await dbClient.db;
    try {
      await db.transaction((txn) async {
        for (final saved in books) {
          final count = await txn.update('booksTable', {'deleted': 1},
              where: 'id = ? AND isbn = ? AND deleted = 0 AND date_added = ? '
                  'AND date_modified = ? AND status = ? AND current_page IS NULL',
              whereArgs: [
                saved.id,
                saved.isbn,
                saved.dateAdded.toIso8601String(),
                saved.dateModified.toIso8601String(),
                saved.status.value
              ]);
          if (count != 1) throw _SearchAddChanged();
        }
      });
      return true;
    } on _SearchAddChanged {
      return false;
    }
  }

  Future<int> updateBook(Book book) async {
    final db = await dbClient.db;

    return db.transaction((txn) async {
      final changes = book.toJSON();
      // the codes may have come while the book was open: they stay unless
      // it's another edition now
      if (book.classification == null) {
        final saved = await txn.query('booksTable',
            columns: ['isbn', 'classification'],
            where: 'id = ?',
            whereArgs: [book.id]);
        if (saved.isNotEmpty && saved.first['isbn'] == book.isbn) {
          changes['classification'] = saved.first['classification'];
        }
      }
      return txn
          .update("booksTable", changes, where: "id = ?", whereArgs: [book.id]);
    });
  }

  // what a status change changes, nothing else: e.g. a cover that came
  // meanwhile isn't overwritten
  static const _statusColumns = [
    'status',
    'rating',
    'tags',
    'readings',
    'current_page',
    'date_modified',
  ];

  /// The status of several books saved together, all of them or none
  Future<void> updateStatuses(List<Book> books) async {
    final db = await dbClient.db;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final book in books) {
        final json = book.toJSON();
        batch.update(
          "booksTable",
          {for (final column in _statusColumns) column: json[column]},
          where: "id = ?",
          whereArgs: [book.id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Only the cover of a book, so that nothing else saved meanwhile is
  /// overwritten
  /// Only the rating, not the rest of the book, which may have changed
  Future<int> updateRating(int id, int? rating) async {
    final db = await dbClient.db;

    return await db.update(
      "booksTable",
      {'rating': rating},
      where: "id = ?",
      whereArgs: [id],
    );
  }

  Future<int> updateCover(int id, bool hasCover, String? blurHash) async {
    final db = await dbClient.db;

    return await db.update(
      "booksTable",
      {'has_cover': hasCover ? 1 : 0, 'blur_hash': blurHash},
      where: "id = ?",
      whereArgs: [id],
    );
  }

  Future<int> deleteBook(int id) async {
    final db = await dbClient.db;

    await db.delete("reading_log", where: 'book_id = ?', whereArgs: [id]);
    await db.delete("book_memo", where: 'book_id = ?', whereArgs: [id]);
    return await db.delete("booksTable", where: 'id = ?', whereArgs: [id]);
  }

  /// Only the page a book is at, with the pages read on [day] logged in
  /// the same transaction from the page it was at as saved
  Future<void> savePage(int bookId, int page, DateTime day) async {
    final db = await dbClient.db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        "booksTable",
        columns: ['current_page'],
        where: 'id = ?',
        whereArgs: [bookId],
      );
      if (rows.isEmpty) return;
      final from = (rows.first['current_page'] as num?)?.toInt() ?? 0;

      await txn.update(
        "booksTable",
        {'current_page': page},
        where: 'id = ?',
        whereArgs: [bookId],
      );
      if (page != from) await _log(txn, bookId, day, from, page);
    });
  }

  /// A book finished on [day]: the pages from the page it was at, or none
  /// when the page wasn't kept. Returns the log row of the day before,
  /// null when there was none, to undo it.
  Future<ReadingLogEntry?> logFinished(
    int bookId,
    int pages,
    DateTime day,
  ) async {
    final db = await dbClient.db;
    return db.transaction((txn) async {
      final previous = await _logRow(txn, bookId, day);
      final rows = await txn.query(
        "booksTable",
        columns: ['current_page'],
        where: 'id = ?',
        whereArgs: [bookId],
      );
      if (rows.isEmpty) return previous;
      final from = (rows.first['current_page'] as num?)?.toInt() ?? pages;
      await _log(txn, bookId, day, from, pages);
      return previous;
    });
  }

  /// The log row of [bookId] on [day] put back to [entry], or removed
  Future<void> restoreLogRow(
    int bookId,
    DateTime day,
    ReadingLogEntry? entry,
  ) async {
    final db = await dbClient.db;
    final key = ReadingLogEntry.dayKey(day);
    await db.transaction((txn) async {
      await txn.delete(
        "reading_log",
        where: 'book_id = ? AND day = ?',
        whereArgs: [bookId, key],
      );
      if (entry != null) await txn.insert("reading_log", entry.toJSON());
    });
  }

  Future<ReadingLogEntry?> _logRow(
    DatabaseExecutor db,
    int bookId,
    DateTime day,
  ) async {
    final rows = await db.query(
      "reading_log",
      where: 'book_id = ? AND day = ?',
      whereArgs: [bookId, ReadingLogEntry.dayKey(day)],
    );
    return rows.isEmpty ? null : ReadingLogEntry.fromJSON(rows.first);
  }

  // the page it was at is kept from the first change of the day, the page
  // it's at now from the last
  Future<void> _log(
    DatabaseExecutor db,
    int bookId,
    DateTime day,
    int fromPage,
    int toPage,
  ) async {
    final key = ReadingLogEntry.dayKey(day);
    final updated = await db.update(
      "reading_log",
      {'to_page': toPage},
      where: 'book_id = ? AND day = ?',
      whereArgs: [bookId, key],
    );
    if (updated == 0) {
      await db.insert("reading_log", {
        'book_id': bookId,
        'day': key,
        'from_page': fromPage,
        'to_page': toPage,
      });
    }
  }

  Future<List<ReadingLogEntry>> getReadingLog() async {
    final db = await dbClient.db;
    final rows = await db.query("reading_log");
    return rows
        .map(ReadingLogEntry.fromJSON)
        .whereType<ReadingLogEntry>()
        .toList();
  }

  Future<Book?> getBook(int id) async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      limit: 1,
      where: 'id = ?',
      whereArgs: [id],
    );

    return result.isNotEmpty
        ? result.map((item) => Book.fromJSON(item)).toList()[0]
        : null;
  }

  Future<List<Book>> getDeletedBooks() async {
    final db = await dbClient.db;

    var result = await db.query(
      "booksTable",
      where: 'deleted = 1',
    );

    return result.isNotEmpty
        ? result.map((item) => Book.fromJSON(item)).toList()
        : [];
  }

  /// The library replaced by [books] at once: if one can't be saved,
  /// the library stays as it was. Returns their ids, in order.
  /// With the reading log of the backup ([log]), which is of the same
  /// book ids; the old log is of other books.
  Future<List<int>> replaceAllBooks(
    List<Book> books, {
    List<ReadingLogEntry> log = const [],
    List<BookMemo> memos = const [],
    DiaryFile? diary,
  }) async {
    final db = await dbClient.db;
    return db.transaction((txn) async {
      if (diary != null) await DiaryStore.replaceIn(txn, diary);
      await txn.delete("booksTable");
      await txn.delete("reading_log");
      await txn.delete("book_memo");
      final batch = txn.batch();
      for (final book in books) {
        batch.insert("booksTable", book.toJSON());
      }
      final ids = await batch.commit();

      final logBatch = txn.batch();
      for (final entry in log) {
        logBatch.insert(
          "reading_log",
          entry.toJSON(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final memo in memos) {
        // numbered again, the ids of the backup aren't needed
        final row = memo.toJSON()..remove('id');
        logBatch.insert("book_memo", row);
      }
      await logBatch.commit(noResult: true);
      return ids.cast<int>();
    });
  }

  Future<int> removeAllBooks() async {
    final db = await dbClient.db;
    await db.delete("reading_log");
    await db.delete("book_memo");
    return await db.delete("booksTable");
  }

  Future<List<int>> createBooks(List<Book> books) async {
    final db = await dbClient.db;
    var batch = db.batch();

    for (final book in books) {
      batch.insert("booksTable", book.toJSON());
    }

    final results = await batch.commit();
    return results.cast<int>();
  }

  Future<List<Object?>> deleteBooks(Set<int> ids) async {
    final db = await dbClient.db;
    var batch = db.batch();

    for (int id in ids) {
      batch.delete("reading_log", where: "book_id = ?", whereArgs: [id]);
      batch.delete("book_memo", where: "book_id = ?", whereArgs: [id]);
      batch.delete("booksTable", where: "id = ?", whereArgs: [id]);
    }
    return await batch.commit();
  }

  Future<List<BookMemo>> getMemos() async {
    final db = await dbClient.db;
    final rows = await db.query("book_memo");
    return rows.map(BookMemo.fromJSON).whereType<BookMemo>().toList();
  }

  /// Saves a new memo, [memo] changed, or one deleted put back with its
  /// id; returns its id
  Future<int> saveMemo(BookMemo memo) async {
    final db = await dbClient.db;
    return db.insert(
      "book_memo",
      memo.toJSON(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMemo(int id) async {
    final db = await dbClient.db;
    await db.delete("book_memo", where: 'id = ?', whereArgs: [id]);
  }

  Future<int> getDatabaseVersion() async {
    final db = await dbClient.db;
    return await db.getVersion();
  }

  /// Only whether the books are deleted, so that nothing else saved
  /// meanwhile is overwritten
  Future<void> setDeleted(Set<int> ids, bool deleted) async {
    final db = await dbClient.db;
    final batch = db.batch();
    for (final id in ids) {
      batch.update(
        "booksTable",
        {'deleted': deleted ? 1 : 0},
        where: "id = ?",
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Save the series edits together. Keep the volume, progress and any
  /// metadata downloaded while the dialog was open.
  Future<void> updateSeries(List<Book> books,
      {required bool alignAuthors}) async {
    if (books.isEmpty) return;
    final db = await dbClient.db;
    final batch = db.batch();
    for (final book in books) {
      final name = book.seriesName?.trim();
      if (book.id == null || name == null || name.isEmpty) {
        throw ArgumentError('A saved book and a series name are required');
      }
      final modified = book.dateModified.toIso8601String();
      if (alignAuthors) {
        batch.rawUpdate(
            'UPDATE booksTable SET series_name = ?, date_modified = ?, '
            'author_reading = CASE WHEN author IS ? THEN author_reading ELSE NULL END, '
            'author = ? WHERE id = ? AND deleted = 0',
            [name, modified, book.author, book.author, book.id]);
      } else {
        batch.update(
            'booksTable', {'series_name': name, 'date_modified': modified},
            where: 'id = ? AND deleted = 0', whereArgs: [book.id]);
      }
    }
    await batch.commit(noResult: true);
  }

  /// Puts the books in [category] by hand, or back where their codes put
  /// them with null. They are read again for it: other tags given meanwhile,
  /// e.g. the one that keeps a book from friends, must stay.
  Future<List<Book>> updateCategories(
      List<int> ids, BookCategory? category, DateTime now) async {
    final db = await dbClient.db;
    return db.transaction((txn) async {
      final changed = <Book>[];
      for (final id in ids) {
        final rows =
            await txn.query('booksTable', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) continue;
        final book = withCategory(Book.fromJSON(rows.first), category)
          ..dateModified = now;
        await txn.update(
          'booksTable',
          {
            'category': book.category,
            'tags': book.tags,
            'date_modified': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        changed.add(book);
      }
      return changed;
    });
  }

  /// The codes of libraries that [books] have now, for those that had none
  /// and are still the same edition. They aren't changed by it for their
  /// reader, so their date stays.
  Future<void> setClassifications(List<Book> books) async {
    final db = await dbClient.db;
    final batch = db.batch();
    for (final book in books) {
      batch.update(
        'booksTable',
        {'classification': book.classification},
        where: 'id = ? AND isbn = ? AND deleted = 0 '
            'AND classification IS NULL',
        whereArgs: [book.id, book.isbn],
      );
    }
    await batch.commit(noResult: true);
  }

  // Only change the selected field. A cover or page saved while the sheet
  // was open must survive. Preserve readings for unchanged authors.
  Future<void> updateMetadata(
      Set<int> ids, BulkEditOption field, String value) async {
    final text = value.trim();
    if (text.isEmpty) throw ArgumentError.value(value);
    final Map<String, Object?> changes;
    switch (field) {
      case BulkEditOption.author:
        changes = {'author': text, 'author_reading': null};
        break;
      case BulkEditOption.publisher:
        changes = {'publisher': text};
        break;
      case BulkEditOption.format:
        changes = {'book_type': BookFormat.values.byName(text).name};
        break;
      case BulkEditOption.delete:
        throw ArgumentError.value(field);
    }
    final db = await dbClient.db;
    final batch = db.batch();
    for (final id in ids) {
      final author = field == BulkEditOption.author;
      batch.update('booksTable', changes,
          where: author
              ? 'id = ? AND deleted = 0 AND author IS NOT ?'
              : 'id = ? AND deleted = 0',
          whereArgs: [id, if (author) text]);
    }
    await batch.commit(noResult: true);
  }

  // what is changed for many books at once. The reading goes with the
  // author, it's of no other.
  static const _bulkFields = [
    ['author', 'author_reading'],
    ['publisher'],
    ['book_type'],
    ['series_name'],
    ['date_modified'],
  ];

  /// What a change of many books can change, to be given to
  /// [restoreBulkFields]
  Future<List<Map<String, Object?>>> getBulkFields(Set<int> ids) async {
    final db = await dbClient.db;
    final batch = db.batch();
    for (final id in ids) {
      batch.query('booksTable',
          columns: ['id', for (final fields in _bulkFields) ...fields],
          where: 'id = ?',
          whereArgs: [id]);
    }
    return [
      for (final rows in await batch.commit())
        ...(rows as List).cast<Map<String, Object?>>(),
    ];
  }

  /// Takes back what changed from [before] to [after], but not what was
  /// changed again since
  Future<void> restoreBulkFields(List<Map<String, Object?>> before,
      List<Map<String, Object?>> after) async {
    final changed = {for (final row in after) row['id']: row};
    final db = await dbClient.db;
    final batch = db.batch();
    for (final old in before) {
      final now = changed[old['id']];
      if (now == null) continue;
      for (final fields in _bulkFields) {
        if (fields.every((field) => old[field] == now[field])) continue;
        batch.update(
            'booksTable', {for (final field in fields) field: old[field]},
            where: now[fields.first] == null
                ? 'id = ? AND ${fields.first} IS NULL'
                : 'id = ? AND ${fields.first} = ?',
            whereArgs: [
              old['id'],
              if (now[fields.first] != null) now[fields.first],
            ]);
      }
    }
    await batch.commit(noResult: true);
  }
}
