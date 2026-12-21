import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/ui/home_screen/home_screen.dart';
import 'package:openreads/ui/settings_screen/widgets/widgets.dart';

class DownloadMissingCoversScreen extends StatefulWidget {
  const DownloadMissingCoversScreen({
    super.key,
    this.bookIDs,
  });

  final List<int>? bookIDs;

  @override
  State<DownloadMissingCoversScreen> createState() =>
      _DownloadMissingCoversScreenState();
}

class _DownloadMissingCoversScreenState
    extends State<DownloadMissingCoversScreen> {
  static const _lookupSize = 50;
  static const _parallelDownloads = 5;

  bool _isDownloading = false;
  String _progress = '';
  int _progressValue = 0;
  List<Book> downloadedCovers = [];

  _startCoverDownload() async {
    setState(() {
      _isDownloading = true;
      _progressValue = 0;
    });

    final books = await bookCubit.allBooks.first;
    await _downloadCovers(books);

    if (!mounted) return;

    setState(() {
      _isDownloading = false;
    });
  }

  _startCoverDownloadForImportedBooks(BuildContext context) async {
    setState(() {
      _isDownloading = true;
      _progressValue = 0;
    });

    final books = await _getListOfBooksFromListOfIDs(widget.bookIDs!);
    await _downloadCovers(books);

    if (!context.mounted) return;

    setState(() {
      _isDownloading = false;
    });

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const HomeScreen(),
      ),
      (route) => false,
    );
  }

  Future<List<Book>> _getListOfBooksFromListOfIDs(List<int> bookIDs) async {
    final listOfBooks = List<Book>.empty(growable: true);

    for (final bookID in widget.bookIDs!) {
      final book = await bookCubit.getBook(bookID);

      if (book != null) {
        listOfBooks.add(book);
      }
    }

    return listOfBooks;
  }

  Future<void> _downloadCovers(List<Book> allBooks) async {
    if (!mounted) return;

    final books = allBooks
        .where((book) => !book.hasCover && (book.isbn?.isNotEmpty ?? false))
        .toList();
    // Japanese covers are got from Hanmoto first, one by one, the rest are
    // looked up in Open Library in batches, its covers by ISBN are limited
    final japanese = books
        .where((book) => NDLSearchService.isJapaneseISBN(book.isbn!))
        .toList();
    final others = books
        .where((book) => !NDLSearchService.isJapaneseISBN(book.isbn!))
        .toList();
    var allDownloaded = true;
    var failedLookups = 0;

    _addProgress(0, books.length);

    for (var j = 0; j < japanese.length; j += _parallelDownloads) {
      final group = japanese.skip(j).take(_parallelDownloads).toList();
      final results = await Future.wait(
        group.map(
          (book) =>
              _downloadCover(book, () => bookCubit.downloadCoverByISBN(book)),
        ),
      );

      if (!mounted) return;

      if (results.contains(null)) allDownloaded = false;
      _addProgress(group.length, books.length);
    }

    for (var i = 0; i < others.length; i += _lookupSize) {
      final batch = others.skip(i).take(_lookupSize).toList();
      final coverUrls =
          await _getCoverUrls(batch) ?? await _getCoverUrls(batch);

      if (!mounted) return;

      if (coverUrls == null) {
        allDownloaded = false;
        failedLookups++;
        // probably offline
        if (failedLookups == 2) break;

        _addProgress(batch.length, books.length);
        continue;
      }

      failedLookups = 0;

      final booksWithCover =
          batch.where((book) => coverUrls.containsKey(book.isbn)).toList();

      _addProgress(batch.length - booksWithCover.length, books.length);

      for (var j = 0; j < booksWithCover.length; j += _parallelDownloads) {
        final group = booksWithCover.skip(j).take(_parallelDownloads).toList();
        final results = await Future.wait(
          group.map(
            (book) => _downloadCover(
              book,
              () => bookCubit.downloadCover(book, coverUrls[book.isbn]!),
            ),
          ),
        );

        if (!mounted) return;

        if (results.contains(null)) allDownloaded = false;
        _addProgress(group.length, books.length);
      }
    }

    if (!allDownloaded) errorSnackBar(LocaleKeys.cover_search_error.tr());
  }

  Future<Map<String, String>?> _getCoverUrls(List<Book> books) async {
    if (!mounted) return null;

    try {
      // Open Library allows 1 request per second
      final wait = Future.delayed(const Duration(seconds: 1));
      final coverUrls = await OpenLibraryService().getCoverUrls(
        books.map((book) => book.isbn!).toList(),
      );
      await wait;

      return coverUrls;
    } catch (error) {
      return null;
    }
  }

  void _addProgress(int value, int total) {
    setState(() {
      _progressValue += value;
      _progress = '$_progressValue/$total';
    });
  }

  /// Whether the cover was saved, null when it couldn't be downloaded
  Future<bool?> _downloadCover(
    Book book,
    Future<bool> Function() download,
  ) async {
    try {
      final isDownloaded = await download();

      if (isDownloaded && mounted) {
        setState(() {
          downloadedCovers.add(book);
        });
      }

      return isDownloaded;
    } catch (error) {
      return null;
    }
  }

  @override
  initState() {
    super.initState();

    // If bookIDs is not null, then we are downloading covers automatically
    // for imported books
    if (widget.bookIDs != null) {
      _startCoverDownloadForImportedBooks(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          LocaleKeys.download_missing_covers.tr(),
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: Column(
        children: [
          _isDownloading
              ? const LinearProgressIndicator(minHeight: 4)
              : const SizedBox(height: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 10, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    LocaleKeys.download_missing_covers_explanation.tr(),
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      widget.bookIDs == null
                          ? _buildStartButton(context)
                          : const SizedBox(),
                      const SizedBox(width: 20),
                      Text(
                        _progress,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _progress != ''
                      ? Text(
                          '${LocaleKeys.downloaded_covers.tr()} (${downloadedCovers.length})',
                          style: const TextStyle(fontSize: 16),
                        )
                      : const SizedBox(),
                  const SizedBox(height: 10),
                  _buildGridOfCovers(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  ElevatedButton _buildStartButton(BuildContext context) {
    return ElevatedButton(
      onPressed: _isDownloading ? null : _startCoverDownload,
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: Theme.of(context).colorScheme.secondary,
        foregroundColor: Theme.of(context).colorScheme.onSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
        ),
      ),
      child: Text(LocaleKeys.start_button.tr()),
    );
  }

  Expanded _buildGridOfCovers() {
    return Expanded(
      child: Scrollbar(
        child: GridView.builder(
          itemCount: downloadedCovers.length,
          itemBuilder: (BuildContext context, int index) {
            final book = downloadedCovers[downloadedCovers.length - index - 1];
            final coverFile = book.getCoverFile();

            return MissingCoverView(coverFile: coverFile);
          },
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 5,
            mainAxisSpacing: 5,
            childAspectRatio: 1 / 1.5,
          ),
        ),
      ),
    );
  }
}
