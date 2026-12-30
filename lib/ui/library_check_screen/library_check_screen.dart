import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/library_lookup.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_book_service.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';
import 'package:permission_handler/permission_handler.dart';

/// Scans books one after another, e.g. in a bookstore, and tells whether
/// they are in the library and which volumes of their series are
class LibraryCheckScreen extends StatefulWidget {
  const LibraryCheckScreen({
    super.key,
    required this.status,
    this.wanted = false,
  });

  // for a book that is added from here
  final BookStatus status;
  final bool wanted;

  @override
  State<LibraryCheckScreen> createState() => _LibraryCheckScreenState();
}

class _LibraryCheckScreenState extends State<LibraryCheckScreen> {
  String? _isbn;
  List<Book> _owned = const [];
  List<Book> _seriesInLibrary = const [];
  NDLSearchResult? _found;
  bool _lookingUp = false;

  // the catalogs couldn't be reached, which isn't a book they don't have
  bool _failed = false;

  // a check started again makes the one before obsolete
  int _checks = 0;

  // the book is in the library as a wanted book
  bool _wanted = false;
  List<Book> _wantedBooks = const [];

  Future<void> _onScan(Code code) async {
    final text = code.text;
    if (!mounted || !code.isValid || text == null) return;

    // ISBN-13 always starts with 978 or 979, other EAN-13 codes are products
    if (!text.startsWith('978') && !text.startsWith('979')) return;

    // the reader keeps reporting the same code while it's in view
    if (text == _isbn) return;
    // the camera goes on under a book being added
    if (ModalRoute.of(context)?.isCurrent == false) return;

    HapticFeedback.mediumImpact();
    await _check(text);
  }

  Future<void> _check(String text) async {
    final check = ++_checks;
    _isbn = text;
    final library = await bookCubit.allBooks.first;
    final inLibrary = findByISBN(text, library);
    // a wanted book isn't owned yet
    final owned = inLibrary.where((e) => !hasTag(e, wantTag)).toList();
    if (!mounted || check != _checks) return;

    setState(() {
      _failed = false;
      _owned = owned;
      _wanted = inLibrary.length > owned.length;
      _wantedBooks = inLibrary.where((e) => hasTag(e, wantTag)).toList();
      _found = null;
      _seriesInLibrary =
          inLibrary.isNotEmpty ? _seriesOf(inLibrary.first, library) : const [];
      _lookingUp = owned.isEmpty && NDLSearchService.isJapaneseISBN(text);
    });

    if (!_lookingUp) return;

    final result = await JapaneseBookService().lookupISBN(isbn: text);
    // another book was scanned in the meantime
    if (!mounted || check != _checks) return;

    final found = result.book;
    setState(() {
      _lookingUp = false;
      _failed = found == null && result.failed;
      _found = found;
      _seriesInLibrary = found != null
          ? _seriesOf(
              Book(
                title: found.title,
                subtitle: found.subtitle,
                author: found.authors.join(', '),
                status: widget.status,
                readings: [],
                dateAdded: DateTime.now(),
                dateModified: DateTime.now(),
              ),
              library,
            )
          : const [];
    });
  }

  List<Book> _seriesOf(Book book, List<Book> library) {
    final key = book.seriesInfo.seriesKey;
    if (key == null) return const [];

    final books = library
        .where((e) => e.seriesInfo.seriesKey == key && !hasTag(e, wantTag))
        .toList();
    final keys = titleSortKeys(books, false);
    books.sort((a, b) => keys[a]!.compareTo(keys[b]!));
    return books;
  }

  // the reader only logs camera errors (denied permission, no camera)
  void _onControllerCreated(CameraController? controller, Exception? error) {
    if (error == null || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(LocaleKeys.camera_error.tr()),
        action: SnackBarAction(
          label: LocaleKeys.open_settings.tr(),
          onPressed: openAppSettings,
        ),
      ),
    );

    Navigator.of(context).pop();
  }

  Future<void> _addBook(String isbn) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLScreen(
          status: widget.status,
          isbn: isbn,
          wanted: widget.wanted,
        ),
      ),
    );
    if (!mounted || _isbn != isbn) return;
    // the books as saved, the one added there is in the library now
    await bookCubit.getAllBooks();
    if (mounted && _isbn == isbn) await _check(isbn);
  }

  // the wanted book is found in a book store and bought
  void _markBought() {
    final now = DateTime.now();
    final bought = [for (final book in _wantedBooks) boughtBook(book, now)];
    for (final book in bought) {
      bookCubit.updateBook(book);
    }

    final seriesKey =
        bought.isNotEmpty ? bought.first.seriesInfo.seriesKey : null;
    setState(() {
      _owned = [..._owned, ...bought];
      _wantedBooks = const [];
      _wanted = false;
      // the bought volume is owned now
      if (seriesKey != null) {
        _seriesInLibrary = [
          ..._seriesInLibrary,
          ...bought.where((e) => e.seriesInfo.seriesKey == seriesKey),
        ]..sort((a, b) =>
            (a.seriesInfo.volume ?? 0).compareTo(b.seriesInfo.volume ?? 0));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          LocaleKeys.check_library.tr(),
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ReaderWidget(
              onScan: _onScan,
              onControllerCreated: _onControllerCreated,
              codeFormat: Format.ean13,
              showGallery: false,
              showToggleCamera: false,
              cropPercent: 0.8,
              scanDelaySuccess: const Duration(milliseconds: 500),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _buildResult(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    final isbn = _isbn;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    if (isbn == null) {
      return Text(LocaleKeys.check_library_hint.tr());
    }

    final isOwned = _owned.isNotEmpty;
    final found = _found;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              isOwned ? Icons.check_circle : Icons.cancel_outlined,
              color: isOwned ? colorScheme.primary : colorScheme.error,
            ),
            const SizedBox(width: 8),
            Text(
              (isOwned ? LocaleKeys.in_library : LocaleKeys.not_in_library)
                  .tr(),
              style: textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final book in _owned)
          Text('${_titleOf(book)} · ${_statusLabel(book.status)}'),
        if (!isOwned && found != null)
          Text(
            [
              found.title,
              found.subtitle,
              found.authors.join(', '),
            ].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
          ),
        if (_wanted) Text(LocaleKeys.wanted_book_in_library.tr()),
        if (_lookingUp) Text(LocaleKeys.looking_up_book.tr()),
        if (_failed)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(LocaleKeys.library_check_failed.tr()),
              TextButton.icon(
                onPressed: () => _check(isbn),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(LocaleKeys.try_again.tr()),
              ),
            ],
          )
        else if (!isOwned && !_lookingUp && found == null)
          Text('ISBN $isbn · ${LocaleKeys.book_details_not_found.tr()}'),
        if (_seriesInLibrary.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            LocaleKeys.series_volumes_in_library.tr(args: [
              _seriesInLibrary
                  .map((e) => volumeLabel(e.seriesInfo))
                  .where((e) => e.isNotEmpty)
                  .join(', '),
            ]),
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
        if (_wanted)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: _markBought,
              child: Text(LocaleKeys.mark_bought.tr()),
            ),
          )
        else if (!isOwned)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: () => _addBook(isbn),
              child: Text(LocaleKeys.add_book.tr()),
            ),
          ),
      ],
    );
  }

  String _titleOf(Book book) => [book.title, book.subtitle]
      .whereType<String>()
      .where((e) => e.isNotEmpty)
      .join(' ');

  String _statusLabel(BookStatus status) {
    switch (status) {
      case BookStatus.read:
        return LocaleKeys.books_finished.tr();
      case BookStatus.inProgress:
        return LocaleKeys.books_in_progress.tr();
      case BookStatus.forLater:
        return LocaleKeys.books_for_later.tr();
      case BookStatus.unfinished:
        return LocaleKeys.books_unfinished.tr();
    }
  }
}
