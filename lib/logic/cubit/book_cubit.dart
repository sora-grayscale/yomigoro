import 'dart:math';
import 'dart:async';
import 'dart:io';

import 'package:openreads/core/helpers/backup/staged_covers.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/core/helpers/library_lookup.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/resources/repository.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/shelf_search.dart';

import 'package:openreads/core/constants/enums/enums.dart';

class SearchAddition {
  const SearchAddition(this.book, this.covers, this.enrich);

  final Book book;
  final List<String> covers;
  final Future<Book?> Function()? enrich;
}

class BookCubit extends Cubit {
  final Repository repository;

  final BehaviorSubject<List<Book>> _booksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<Book>> _finishedBooksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<Book>> _inProgressBooksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<Book>> _toReadBooksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<Book>> _deletedBooksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<Book>> _unfinishedBooksFetcher =
      BehaviorSubject<List<Book>>();
  final BehaviorSubject<List<ShelfMatch>> _searchBooksFetcher =
      BehaviorSubject<List<ShelfMatch>>();
  final BehaviorSubject<List<int>> _finishedYearsFetcher =
      BehaviorSubject<List<int>>();
  final BehaviorSubject<List<String>> _tagsFetcher =
      BehaviorSubject<List<String>>();
  final BehaviorSubject<List<String>> _authorsFetcher =
      BehaviorSubject<List<String>>();
  final BehaviorSubject<List<String>> _publishersFetcher =
      BehaviorSubject<List<String>>();
  final BehaviorSubject<Book?> _bookFetcher = BehaviorSubject<Book?>();
  final BehaviorSubject<List<Book>?> _booksWithSameTagFetcher =
      BehaviorSubject<List<Book>?>();
  final BehaviorSubject<List<Book>?> _booksWithSamePublisherFetcher =
      BehaviorSubject<List<Book>?>();

  Stream<List<Book>> get allBooks => _booksFetcher.stream;

  /// The books not deleted as last loaded, null before
  List<Book>? get allBooksNow => _booksFetcher.valueOrNull;
  Stream<List<Book>> get finishedBooks => _finishedBooksFetcher.stream;
  Stream<List<Book>> get inProgressBooks => _inProgressBooksFetcher.stream;
  Stream<List<Book>> get toReadBooks => _toReadBooksFetcher.stream;
  Stream<List<Book>> get deletedBooks => _deletedBooksFetcher.stream;
  Stream<List<Book>> get unfinishedBooks => _unfinishedBooksFetcher.stream;
  Stream<List<ShelfMatch>> get searchBooks => _searchBooksFetcher.stream;
  Stream<List<int>> get finishedYears => _finishedYearsFetcher.stream;
  Stream<List<String>> get tags => _tagsFetcher.stream;
  Stream<List<String>> get authors => _authorsFetcher.stream;
  Stream<List<String>> get publishers => _publishersFetcher.stream;
  Stream<List<Book>?> get booksWithSameTag => _booksWithSameTagFetcher.stream;
  Stream<List<Book>?> get booksWithSamePublisher =>
      _booksWithSamePublisherFetcher.stream;

  Stream<Book?> get book => _bookFetcher.stream;

  BookCubit({Repository? repository})
      : repository = repository ?? Repository(),
        super(null) {
    BookMemos.byBook.addListener(_memosChanged);
    _initLoad();
  }

  // a memo written or deleted changes what the search finds
  void _memosChanged() {
    if (_searchQuery.isNotEmpty) getSearchBooks(_searchQuery);
  }

  @override
  Future<void> close() {
    BookMemos.byBook.removeListener(_memosChanged);
    return super.close();
  }

  Future<void> _initLoad() async {
    if (!await _checkIfCoverMigrationDone()) {
      await _migrateCoversFromDatabaseToStorage();
    }

    getFinishedBooks();
    getInProgressBooks();
    getToReadBooks();
    getUnfinishedBooks();
    getAllBooks();
  }

  Future<void> getAllBooks({
    bool getTags = true,
    bool getAuthors = true,
    bool getPublishers = true,
  }) async {
    List<Book> books = await repository.getAllNotDeletedBooks();
    _booksFetcher.sink.add(books);
    if (_searchQuery.isNotEmpty) getSearchBooks(_searchQuery);

    if (getTags) {
      _tagsFetcher.sink.add(_getTags(books));
    }

    if (getAuthors) {
      _authorsFetcher.sink.add(_getAuthors(books));
    }

    if (getPublishers) {
      _publishersFetcher.sink.add(_getPublishers(books));
    }
  }

  Future<int> removeAllBooks() async {
    final count = await repository.removeAllBooks();

    await getAllBooks();
    await getAllBooksByStatus();
    await ReadingLog.load();
    await BookMemos.load();

    return count;
  }

  Future<void> getAllBooksByStatus() async {
    await getFinishedBooks();
    await getInProgressBooks();
    await getToReadBooks();
    await getUnfinishedBooks();
  }

  Future<void> getFinishedBooks() async {
    List<Book> books = await repository.getBooks(0);

    _finishedBooksFetcher.sink.add(books);
    _finishedYearsFetcher.sink.add(_getFinishedYears(books));
  }

  Future<void> getInProgressBooks() async {
    List<Book> books = await repository.getBooks(1);
    _inProgressBooksFetcher.sink.add(books);
  }

  Future<void> getToReadBooks() async {
    List<Book> books = await repository.getBooks(2);
    _toReadBooksFetcher.sink.add(books);
  }

  Future<void> getDeletedBooks() async {
    List<Book> books = await repository.getDeletedBooks();
    _deletedBooksFetcher.sink.add(books);
  }

  Future<void> getUnfinishedBooks() async {
    List<Book> books = await repository.getBooks(3);
    _unfinishedBooksFetcher.sink.add(books);
  }

  // the search shown, done again when books change so that it doesn't
  // show them as they were
  String _searchQuery = '';

  // a search answered late isn't shown over the one typed after it
  int _searches = 0;

  /// The books on the shelf with [query], best first. They're searched
  /// as loaded, not read again at every letter.
  Future<void> getSearchBooks(String query) async {
    _searchQuery = query;
    final search = ++_searches;
    if (query.trim().isEmpty) {
      _searchBooksFetcher.sink.add(const []);
      return;
    }
    final books =
        _booksFetcher.valueOrNull ?? await repository.getAllNotDeletedBooks();
    if (search != _searches) return;
    _searchBooksFetcher.sink
        .add(searchShelf(books, query, memos: BookMemos.texts));
  }

  /// The last book the user added, for the shelf to go where it is
  static final added = ValueNotifier<Book?>(null);

  Future<int> addBook(
    Book book, {
    bool refreshBooks = true,
    Uint8List? cover,
  }) async {
    final bookID = await repository.insertBook(book);

    await _saveCoverToStorage(bookID, cover);

    if (refreshBooks) {
      getAllBooksByStatus();
      getAllBooks();
    }
    return bookID;
  }

  // Include inserts still waiting for a shelf refresh in duplicate checks,
  // even if a different catalog returns the same volume under another ISBN.
  final _adding = <Book>[];

  Future<Book?> addSearchBook(
      Book book, List<String> covers, Future<Book?> Function()? enrich) async {
    final saved = await addSearchBatch([SearchAddition(book, covers, enrich)]);
    return saved.isEmpty ? null : saved.single;
  }

  Future<List<Book>> addSearchBatch(List<SearchAddition> candidates) async {
    if (candidates.isEmpty) return [];
    final status = candidates.first.book.status;
    if (candidates.any((c) => c.book.status != status)) {
      throw ArgumentError('Choose one shelf for the selection');
    }
    final library = allBooksNow ?? await allBooks.first;
    final existing = library.followedBy(_adding);
    final index = candidates.length > 1 ? NewBookIndex(existing) : null;
    final accepted = candidates
        .where((c) =>
            index?.reserve(c.book) ?? findDuplicates(c.book, existing).isEmpty)
        .toList();
    if (accepted.isEmpty) return [];
    final books = accepted.map((c) => c.book).toList();
    _adding.addAll(books);
    try {
      final ids = books.length == 1
          ? [await addBook(books.single, refreshBooks: false)]
          : await repository.insertBooks(books);
      final saved = [
        for (var i = 0; i < ids.length; i++) books[i].copyWith(id: ids[i])
      ];
      added.value = saved.last;
      unawaited(_refreshSearchAdd(books));
      for (var i = 0; i < saved.length; i++) {
        _searchQueue[saved[i]] = accepted[i];
      }
      while (_activeWorkers < 3 && _searchQueue.isNotEmpty) {
        unawaited(_completeSearchBooks());
      }
      return saved;
    } catch (_) {
      _adding.removeWhere(books.contains);
      rethrow;
    }
  }

  // Share the download limit across consecutive searches. The exact saved
  // objects are also held by Undo, so pending work can be dropped safely.
  final _searchQueue = <Book, SearchAddition>{};
  int _activeWorkers = 0;

  Future<void> _completeSearchBooks() async {
    _activeWorkers++;
    try {
      while (_searchQueue.isNotEmpty) {
        final book = _searchQueue.keys.first;
        final job = _searchQueue.remove(book)!;
        final enrich = job.enrich;
        try {
          await Future.wait<void>([
            if (job.covers.isNotEmpty)
              CoverFetcher.instance
                  .fetch(book.id!, job.covers)
                  .then<void>((_) {}),
            if (enrich != null) _fillSearchDetails(book, enrich),
          ]);
        } catch (_) {
          // A missing cover must not stop the rest of the queue.
        }
      }
    } finally {
      _activeWorkers--;
    }
  }

  Future<bool> undoSearchBatch(List<Book> saved) async {
    if (!await repository.undoSearchBatch(saved)) return false;
    for (final book in saved) {
      _searchQueue.remove(book);
    }
    await refreshAllBooks();
    return true;
  }

  Future<void> _refreshSearchShelf(BookStatus status) async {
    await Future.wait([
      getAllBooks(),
      status == BookStatus.read ? getFinishedBooks() : getToReadBooks(),
    ]);
  }

  Future<void> _refreshSearchAdd(List<Book> books) async {
    try {
      await _refreshSearchShelf(books.first.status);
    } finally {
      _adding.removeWhere(books.contains);
    }
  }

  Future<void> _fillSearchDetails(
      Book saved, Future<Book?> Function() enrich) async {
    try {
      final enriched = await enrich();
      if (enriched != null &&
          await repository.fillSearchDetails(saved, enriched)) {
        await _refreshSearchShelf(saved.status);
      }
    } catch (_) {
      // Optional details do not affect the successful insert.
    }
  }

  Future<bool> undoSearchAdd(Book saved) async {
    if (!await repository.undoSearchAdd(saved)) return false;
    _searchQueue.remove(saved);
    await refreshAllBooks();
    return true;
  }

  Future<List<int>> importAdditionalBooks(List<Book> books) async {
    final importedBookIDs = await repository.insertBooks(books);
    await getAllBooksByStatus();
    await getAllBooks();
    return importedBookIDs;
  }

  Future<List<Book>> getAllBooksIncludingDeleted() => repository.getAllBooks();

  Future<int> getDatabaseVersion() => repository.getDatabaseVersion();

  // lists are not refreshed, call refreshAllBooks() after saving covers
  Future<List<int>> insertBooks(List<Book> books) =>
      repository.insertBooks(books);

  Future<void> saveCovers(Map<int, Uint8List> covers) async {
    for (final cover in covers.entries) {
      await _saveCoverToStorage(cover.key, cover.value);
    }
  }

  Future<void> deleteBooks(Set<int> ids) async {
    await repository.deleteBooks(ids);

    for (final id in ids) {
      final coverFile = File('${appDocumentsDirectory.path}/$id.jpg');
      if (coverFile.existsSync()) await coverFile.delete();
    }

    await refreshAllBooks();
    await ReadingLog.load();
    await BookMemos.load();
  }

  /// The rating alone saved, e.g. tapped on the stars
  Future<void> setRating(int id, int? rating) async {
    await repository.updateRating(id, rating);
    await refreshBook(id);
  }

  // A page entry only changes one row. Use the actual saved book, never
  // the copy that may be displayed as a series or in a filtered list.
  Future<void> refreshReadingPage(int id) async {
    final book = await getBook(id);
    final all = allBooksNow;
    final reading = _inProgressBooksFetcher.valueOrNull;
    final allIndex = all?.indexWhere((b) => b.id == id) ?? -1;
    final readingIndex = reading?.indexWhere((b) => b.id == id) ?? -1;
    if (book == null ||
        book.deleted ||
        book.status != BookStatus.inProgress ||
        all == null ||
        reading == null ||
        allIndex < 0 ||
        readingIndex < 0 ||
        all[allIndex].status != BookStatus.inProgress) {
      await getAllBooksByStatus();
      await getAllBooks();
      return;
    }
    _inProgressBooksFetcher.add(List<Book>.of(reading)..[readingIndex] = book);
    _booksFetcher.add(List<Book>.of(all)..[allIndex] = book);
    if (_searchQuery.isNotEmpty) await getSearchBooks(_searchQuery);
  }

  /// The book and the lists after the book was changed in the database
  Future<void> refreshBook(int id) async {
    await getBook(id);
    await getAllBooksByStatus();
    await getAllBooks();
  }

  /// The library replaced by [books], with [covers] in the same order; the
  /// library stays as it was if they can't be saved
  Future<void> replaceAllBooks(
    List<Book> books,
    List<Uint8List?> covers, {
    List<ReadingLogEntry> log = const [],
    List<BookMemo> memos = const [],
    DiaryFile? diary,
  }) async {
    // those of an old backup have no ids: known before they are saved, as
    // the covers are of them
    var last = books.fold(0, (int last, book) => max(last, book.id ?? 0));
    for (final book in books) {
      book.id ??= ++last;
    }
    final staged = await StagedCovers.write(
        appDocumentsDirectory, [for (final book in books) book.id!], covers);
    try {
      await repository.replaceAllBooks(books,
          log: log, memos: memos, diary: diary);
    } catch (_) {
      await staged.discard();
      rethrow;
    }
    try {
      await staged.putInPlace();
    } finally {
      // the pictures shown until now were of other books
      imageCache
        ..clear()
        ..clearLiveImages();
      await refreshAllBooks();
    }
  }

  /// Deletes the books, or restores deleted ones, and nothing else
  Future<void> setDeleted(Set<int> ids, bool deleted) async {
    await repository.setDeleted(ids, deleted);
    await refreshAllBooks();
  }

  Future<void> refreshAllBooks() async {
    await getAllBooksByStatus();
    await getAllBooks();
    await getDeletedBooks();
  }

  Future _saveCoverToStorage(int? bookID, Uint8List? cover) async {
    if (bookID == null || cover == null) return;

    final file = File('${appDocumentsDirectory.path}/$bookID.jpg');
    await file.writeAsBytes(cover);
  }

  /// The status of several books saved together (see
  /// [Repository.updateStatuses]), the lists refreshed once
  Future<void> updateStatuses(List<Book> books) async {
    if (books.isEmpty) return;
    await repository.updateStatuses(books);
    await getAllBooksByStatus();
    await getAllBooks();
  }

  Future<void> updateBook(
    Book book, {
    Uint8List? cover,
    BuildContext? context,
  }) async {
    await repository.updateBook(book);
    await _saveCoverToStorage(book.id!, cover);

    if (context != null && context.mounted) {
      // This looks bad but we need to wait for cover to be saved to storage
      // before updating current book
      context.read<CurrentBookCubit>().setBook(book.copyWith());
    }

    emit(null);

    getBook(book.id!);
    getAllBooksByStatus();
    getAllBooks();
  }

  Future<void> updateSeries(List<Book> books,
      {required bool alignAuthors}) async {
    if (books.isEmpty) return;
    await repository.updateSeries(books, alignAuthors: alignAuthors);
    await getAllBooksByStatus();
    await getAllBooks();
  }

  /// Puts [books] in [category] by hand, or back where their codes put them
  /// with null
  Future<List<Book>> setCategory(
      List<Book> books, BookCategory? category) async {
    final changed = await repository.updateCategories(
        [for (final book in books) book.id!], category, DateTime.now());
    await getAllBooksByStatus();
    await getAllBooks();
    return changed;
  }

  /// Keeps the codes of libraries [books] have now. The shelf is shown again
  /// with them once [refresh]ed.
  Future<void> setClassifications(List<Book> books,
      {required bool refresh}) async {
    await repository.setClassifications(books);
    if (!refresh) return;
    await getAllBooksByStatus();
    await getAllBooks();
  }

  Future<void> updateMetadata(
      Set<int> ids, BulkEditOption field, String value) async {
    if (ids.isEmpty) return;
    await repository.updateMetadata(ids, field, value);
    await getAllBooksByStatus();
    await getAllBooks();
  }

  Future<void> deleteBook(int id) async {
    await repository.deleteBook(id);
    await getAllBooksByStatus();
    await getAllBooks();
    await getDeletedBooks();
    await ReadingLog.load();
    await BookMemos.load();
  }

  Future<Book?> getBook(int id) async {
    Book? book = await repository.getBook(id);
    _bookFetcher.sink.add(book);

    return book;
  }

  List<int> _getFinishedYears(List<Book> books) {
    final years = List<int>.empty(growable: true);

    for (var book in books) {
      for (var date in book.readings) {
        if (date.finishDate != null) {
          if (!years.contains(date.finishDate!.year)) {
            //TODO check if years should be duplicated or not
            years.add(date.finishDate!.year);
          }
        }
      }
    }

    years.sort((a, b) => b.compareTo(a));

    return years;
  }

  List<String> _getTags(List<Book> books) => <String>{
        for (final book in books)
          if (book.tags != null) ...book.tags!.split('|||||'),
      }.toList()
        ..sort();

  List<String> _getAuthors(List<Book> books) =>
      books.map((book) => book.author).toSet().toList()..sort();

  List<String> _getPublishers(List<Book> books) => <String>{
        for (final book in books)
          if (book.publisher?.isNotEmpty == true) book.publisher!,
      }.toList()
        ..sort();

  Future<bool> _checkIfCoverMigrationDone() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final bool? check = prefs.getBool(SharedPreferencesKeys.coverMigrationDone);

    return check == true ? true : false;
  }

  Future<void> _migrateCoversFromDatabaseToStorage() async {
    List<Book> allBooks = await repository.getAllBooks();

    for (var book in allBooks) {
      if (book.cover != null) {
        final directory = await getApplicationDocumentsDirectory();
        final file = File('${directory.path}/${book.id}.jpg');

        await file.writeAsBytes(book.cover!);

        Book updatedBook = book.copyWithNullCover();
        updatedBook = book.copyWith(hasCover: true);

        await repository.updateBook(updatedBook);
      }
    }

    await _saveCoverMigrationStatus();
  }

  Future<void> _saveCoverMigrationStatus() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    prefs.setBool(SharedPreferencesKeys.coverMigrationDone, true);
  }

  Future<void> getBooksWithSameTag(String tag) async {
    _booksWithSameTagFetcher.sink.add(null);

    List<Book> books = await repository.getBooksWithSameTag(tag);

    _booksWithSameTagFetcher.sink.add(books);
  }

  Future<void> getBooksWithSamePublisher(String publisher) async {
    _booksWithSamePublisherFetcher.sink.add(null);

    List<Book> books = await repository.getBooksWithSamePublisher(publisher);

    _booksWithSamePublisherFetcher.sink.add(books);
  }

  /// False when no one has the cover, throws when it can't be downloaded
  Future<bool> downloadCoverByISBN(Book book) async {
    if (book.isbn == null) return false;
    if (book.isbn!.isEmpty) return false;

    final cover = await OpenLibraryService().findCover(book.isbn!);
    if (cover == null) return false;

    return _saveCover(book, cover);
  }

  /// False when the URL has no cover, throws when it can't be downloaded
  Future<bool> downloadCover(Book book, String url) async {
    final cover = await OpenLibraryService().getCoverByUrl(url);
    if (cover == null) return false;

    return _saveCover(book, cover);
  }

  // only the cover columns are written: the book could be edited or deleted
  // while its cover was downloaded
  Future<bool> _saveCover(Book book, Uint8List cover) async {
    final blurHash = await createBlurHash(cover);

    final currentBook = await repository.getBook(book.id!);
    if (currentBook == null || currentBook.deleted) return false;
    if (currentBook.hasCover) return true;
    if (currentBook.isbn != book.isbn) return false;

    final file = File('${appDocumentsDirectory.path}/${book.id}.jpg');
    await file.writeAsBytes(cover);
    await repository.updateCover(book.id!, true, blurHash);

    getAllBooksByStatus();
    getAllBooks();
    return true;
  }
}
