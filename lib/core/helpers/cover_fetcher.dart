import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/japanese_book_service.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// Gets a cover for a book that's already saved, so that saving doesn't
/// wait for it: the book is shown at once and the cover appears when it's
/// there.
class CoverFetcher {
  CoverFetcher({
    required this.directory,
    required this.getBook,
    required this.saveBook,
    http.Client? client,
    this.blurHash = createBlurHash,
  }) : client = client ?? http.Client();

  final Directory directory;
  final Future<Book?> Function(int id) getBook;
  final Future<void> Function(Book book) saveBook;
  final http.Client client;
  final Future<String?> Function(Uint8List cover) blurHash;

  static CoverFetcher? _instance;
  static CoverFetcher get instance => _instance ??= CoverFetcher(
        directory: appDocumentsDirectory,
        getBook: bookCubit.repository.getBook,
        saveBook: (book) async {
          await bookCubit.repository
              .updateCover(book.id!, book.hasCover, book.blurHash);
          await bookCubit.refreshAllBooks();
        },
      );

  /// A cover server that doesn't answer isn't waited for
  static const timeout = Duration(seconds: 20);

  /// Books whose covers are being got, e.g. to show it on the book screen
  final pending = ValueNotifier<Set<int>>(const {});

  static final _covered = StreamController<Book>.broadcast();

  /// Books saved with a cover got here, for the book shown to have it;
  /// only their covers are new
  static Stream<Book> get covered => _covered.stream;

  /// Covers of a book found by its ISBN. Hanmoto's are large but only
  /// publishers who joined send them, Open Library has some Japanese books,
  /// NDL Search has a small cover of most of them, so it comes last
  static List<String> urlsForISBN(String isbn) => [
        if (NDLSearchService.isJapaneseISBN(isbn))
          OpenBDService.getHanmotoCoverUrl(isbn),
        'https://covers.openlibrary.org/b/isbn/$isbn-L.jpg?default=false',
        if (NDLSearchService.isJapaneseISBN(isbn))
          NDLSearchService.thumbnailUrl(isbn),
      ];

  /// The first cover of [urls] there is, or null
  static Future<Uint8List?> download(
    List<String> urls, {
    http.Client? client,
  }) async {
    for (final url in urls) {
      try {
        final uri = Uri.parse(url);
        final headers = NDLSearchService.coverHeaders(url);
        final response = await (client == null
                ? http.get(uri, headers: headers)
                : client.get(uri, headers: headers))
            .timeout(timeout);

        // e.g. 404 when there is no cover for the ISBN; a few bytes are
        // a blank image
        if (response.statusCode == 200 && response.bodyBytes.length >= 500) {
          return response.bodyBytes;
        }
      } catch (_) {
        // no connection or no answer, try the next one
      }
    }
    return null;
  }

  /// Saves the first cover of [urls] for the book [bookID] and returns the
  /// book with it. Null when there's none, or when the book got a cover
  /// another way or was deleted in the meantime.
  Future<Book?> fetch(int bookID, List<String> urls) async {
    if (urls.isEmpty || pending.value.contains(bookID)) return null;
    pending.value = {...pending.value, bookID};

    try {
      final cover = await download(urls, client: client);
      if (cover == null) return null;
      final hash = await blurHash(cover);
      final temp = File('${directory.path}/$bookID.jpg.part');
      await temp.writeAsBytes(cover);

      // the book as it is now, not as it was saved: it may have been
      // changed while the cover was coming. Read and written with nothing
      // awaited between but the file's rename, so no change is lost
      final book = await getBook(bookID);
      if (book == null || book.deleted || book.hasCover) {
        await temp.delete();
        return null;
      }

      final file = await temp.rename('${directory.path}/$bookID.jpg');
      final withCover = book.copyWith(hasCover: true, blurHash: hash);
      await saveBook(withCover);
      await FileImage(file).evict();
      _covered.add(withCover);
      return withCover;
    } catch (_) {
      // the book stays without a cover
      final temp = File('${directory.path}/$bookID.jpg.part');
      if (temp.existsSync()) temp.deleteSync();
      return null;
    } finally {
      pending.value = {...pending.value}..remove(bookID);
    }
  }
}
