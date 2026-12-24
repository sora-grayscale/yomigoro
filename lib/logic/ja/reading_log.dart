import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/resources/repository.dart';

/// A finish logged, to undo it with the status change
class LoggedFinish {
  const LoggedFinish(this.bookId, this.day, this.previous);

  final int bookId;
  final DateTime day;

  // the row of the day before the finish, null when there was none
  final ReadingLogEntry? previous;
}

/// The pages read each day, for the reading calendar
class ReadingLog {
  ReadingLog._();

  static Repository? _repository;
  static Repository get _repo => _repository ??= Repository();

  @visibleForTesting
  static set repository(Repository? repository) => _repository = repository;

  /// The log as it's saved, loaded with [load] and kept up to date
  static final entries = ValueNotifier<List<ReadingLogEntry>>(const []);

  // Log rows have day precision. Break same-day ties during this session.
  static int? _lastPageBookId;
  static int? get lastPageBookId => _lastPageBookId;

  static final _loaded = Completer<void>();

  /// When it was read for the first time
  static Future<void> get loaded => _loaded.future;
  static bool get isLoaded => _loaded.isCompleted;

  static Future<void> load() async {
    entries.value = await _repo.getReadingLog();
    if (!_loaded.isCompleted) _loaded.complete();
  }

  static DateTime _today(DateTime? now) {
    final time = now ?? DateTime.now();
    return DateTime(time.year, time.month, time.day);
  }

  /// Saves the page [book] is at and logs the pages read today, from the
  /// page it was at as saved: from 0 when no page was saved, a book is
  /// mostly tracked from its start. Moving the page back is a correction
  /// or a re-read, no pages; a book finished and read again on the same
  /// day keeps the day's row, so the pages of the day are those of the
  /// re-read only, which is rare enough to be left. Nothing else of the book is written, so a
  /// book shown with other details (e.g. a series) isn't saved as shown.
  static Future<Book> savePage(Book book, int page, {DateTime? now}) async {
    final updated = book.copyWith(currentPage: page);
    final id = book.id;
    if (id == null) return updated;

    await _repo.savePage(id, page, _today(now));
    _lastPageBookId = id;
    await bookCubit.refreshReadingPage(id);
    await load();
    return updated;
  }

  /// [book] finished on [now]: the pages from where it was are read
  /// then. A book whose page wasn't kept is read that day, with no pages
  /// counted: they were read on days not known. Called before the book is
  /// saved as finished.
  static Future<LoggedFinish?> recordFinished(
    Book book, {
    DateTime? now,
  }) async {
    final id = book.id;
    if (id == null) return null;
    // without its pages, the day is marked at the page it's at
    final pages = book.pages ?? 0;
    final last = pages > 0 ? pages : book.currentPage ?? 0;

    final day = _today(now);
    final previous = await _repo.logFinished(id, last, day);
    await load();
    return LoggedFinish(id, day, previous);
  }

  /// [book] was read on [day], by a page not known: a day without pages
  static Future<void> markDay(Book book, DateTime day) async {
    final id = book.id;
    if (id == null) return;
    final date = _today(day);
    await load();
    if (entries.value.any((e) => e.bookId == id && e.day == date)) return;
    // the pages of the day begin where the book is, if any are read yet
    final page = book.currentPage ?? 0;
    await _repo.restoreLogRow(id, date,
        ReadingLogEntry(bookId: id, day: date, fromPage: page, toPage: page));
    await load();
  }

  /// Takes back [markDay], unless pages came to the day since
  static Future<void> unmarkDay(Book book, DateTime day) async {
    final date = _today(day);
    await load();
    for (final entry in entries.value) {
      if (entry.bookId == book.id && entry.day == date && entry.isMark) {
        await _repo.restoreLogRow(entry.bookId, date, null);
      }
    }
    await load();
  }

  /// The log as it was before [finish]
  static Future<void> undoFinished(LoggedFinish finish) async {
    await _repo.restoreLogRow(finish.bookId, finish.day, finish.previous);
    await load();
  }
}
