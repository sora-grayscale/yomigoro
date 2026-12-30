import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/core/helpers/library_lookup.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/resources/japanese_book_service.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';
import 'package:permission_handler/permission_handler.dart';

enum _ScanState { lookingUp, found, notFound, failed, inLibrary, wanted }

class _ScannedBook {
  _ScannedBook(this.isbn, {this.wanted = false});

  final String isbn;

  // to be wanted (ほしい), e.g. scanned from the wanted books
  bool wanted;
  _ScanState state = _ScanState.lookingUp;
  NDLSearchResult? result;

  // found, with details (e.g. the pages) still to come from NDL Search:
  // added once they've come, so they aren't left out
  bool detailsPending = false;

  bool get canBeAdded => state == _ScanState.found && !detailsPending;
}

/// Scans many books one after another and adds them all at once. With
/// [fromInbox], the books scanned to be added later (「あとで登録」) are
/// looked up instead, without the camera.
class BulkScanScreen extends StatefulWidget {
  const BulkScanScreen({
    super.key,
    required this.status,
    this.wanted = false,
    this.fromInbox = false,
  });

  final BookStatus status;

  // books added from the wanted books get the tag ほしい
  final bool wanted;

  final bool fromInbox;

  @override
  State<BulkScanScreen> createState() => _BulkScanScreenState();
}

class _BulkScanScreenState extends State<BulkScanScreen> {
  final _books = <_ScannedBook>[];

  /// Where the books go. Those of the inbox can be wanted or not each, until
  /// it's chosen for all.
  late ShelfTab _target = widget.wanted && widget.status == BookStatus.forLater
      ? ShelfTab.wanted
      : ShelfTab.values.firstWhere((e) => e.status == widget.status);

  void _setTarget(ShelfTab target) {
    setState(() {
      _target = target;
      if (target.status != BookStatus.forLater) return;
      for (final book in _books) {
        book.wanted = target == ShelfTab.wanted;
      }
    });
    if (target.status == BookStatus.forLater) {
      ScanInbox.setWanted(_books.map((e) => e.isbn), target == ShelfTab.wanted);
    }
  }

  bool _goesToWanted(_ScannedBook book) =>
      book.wanted && _target.status == BookStatus.forLater;

  // NDL Search limits simultaneous requests, so books are looked up in turn
  Future<void> _lookups = Future.value();

  @override
  void initState() {
    super.initState();
    if (widget.fromInbox) _openInbox();
  }

  // the books kept for later, looked up again
  Future<void> _openInbox() async {
    await ScanInbox.load();
    if (!mounted) return;
    final books = [
      for (final entry in ScanInbox.entries.value)
        _ScannedBook(entry.isbn, wanted: entry.wanted),
    ];
    setState(() {
      _books.addAll(books);
      if (books.isNotEmpty && books.every((e) => e.wanted)) {
        _target = ShelfTab.wanted;
      }
    });
    for (final book in books) {
      await _checkAndLookUp(book);
    }
  }

  // added meanwhile, e.g. by hand: taken off the list
  Future<bool> _markIfInLibrary(_ScannedBook book,
      {bool reload = false}) async {
    // after a book was added elsewhere, the books as saved
    if (reload) await bookCubit.getAllBooks();
    final library = await bookCubit.allBooks.first;
    final inLibrary = findByISBN(book.isbn, library);
    if (inLibrary.isEmpty) return false;
    // a wanted book is changed in the library instead of added again
    final isWanted = inLibrary.every((e) => hasTag(e, wantTag));
    if (mounted) {
      setState(() =>
          book.state = isWanted ? _ScanState.wanted : _ScanState.inLibrary);
    }
    await ScanInbox.remove([book.isbn]);
    return true;
  }

  Future<void> _checkAndLookUp(_ScannedBook book) async {
    if (await _markIfInLibrary(book)) return;
    // removed, or let go when leaving, while the library was checked
    if (!mounted || !_books.contains(book)) return;
    // kept at once, until it's added or removed: a scan isn't lost if the
    // app is closed while it's looked up
    if (!widget.fromInbox) {
      await ScanInbox.add([book.isbn], wanted: book.wanted);
    }
    // an error doesn't stop the next lookups
    _lookups = _lookups.then((_) => _lookUp(book)).catchError((_) {
      if (mounted && _books.contains(book)) {
        setState(() => book.state = _ScanState.failed);
      }
    });
  }

  // books scanned and not added, kept for later unless they're let go
  List<_ScannedBook> get _notAdded => _books
      .where((e) =>
          e.state != _ScanState.inLibrary && e.state != _ScanState.wanted)
      .toList();

  // leaving with books not added: they're kept for later, or let go
  Future<void> _confirmLeave() async {
    final route = ModalRoute.of(context);
    final books = _notAdded;
    final keep = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.scan_not_added.plural(books.length)),
        content: Text(LocaleKeys.scan_keep_for_later_hint.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(LocaleKeys.discard.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(LocaleKeys.keep_for_later.tr()),
          ),
        ],
      ),
    );
    if (keep == null || !mounted) return;
    // with any scanned while the dialog was open
    if (!keep) ScanInbox.remove(_notAdded.map((e) => e.isbn));
    // left already, e.g. by a back gesture: not closed twice
    if (route?.isCurrent != true) return;
    setState(() => _books.clear());
    Navigator.of(context).pop();
  }

  Future<void> _onScan(Code code) async {
    final text = code.text;
    if (!mounted || !code.isValid || text == null) return;

    // ISBN-13 always starts with 978 or 979, other EAN-13 codes are products
    if (!text.startsWith('978') && !text.startsWith('979')) return;

    // the reader keeps reporting a code while it's in view
    if (_books.any((e) => e.isbn == text)) return;

    HapticFeedback.mediumImpact();

    final book = _ScannedBook(text, wanted: _target == ShelfTab.wanted);
    setState(() => _books.insert(0, book));

    await _checkAndLookUp(book);
  }

  Future<void> _lookUp(_ScannedBook book) async {
    // left, or removed while waiting: not looked up
    if (!mounted || !_books.contains(book)) return;
    // removed while waiting, or a book only Open Library might have
    if (!_books.contains(book) || !NDLSearchService.isJapaneseISBN(book.isbn)) {
      if (mounted) setState(() => book.state = _ScanState.notFound);
      return;
    }

    final lookup = await JapaneseBookService().lookupISBN(isbn: book.isbn);
    // removed while it was looked up: not kept again
    if (!mounted || !_books.contains(book)) return;

    // no signal: kept to be looked up again later
    if (lookup.failed) {
      setState(() => book.state = _ScanState.failed);
      return;
    }

    setState(() {
      book.result = lookup.book;
      book.state = lookup.book != null ? _ScanState.found : _ScanState.notFound;
    });

    // NDL Search adds e.g. the number of pages a bit later, it's waited for
    // so the next lookup doesn't ask NDL Search at the same time
    final moreDetails = lookup.moreDetails;
    if (moreDetails == null) return;

    setState(() => book.detailsPending = true);
    final details = await moreDetails
        .timeout(const Duration(seconds: 25), onTimeout: () => null)
        .catchError((_) => null);
    if (!mounted) return;

    setState(() {
      book.detailsPending = false;
      if (details != null && book.result != null) {
        book.result = book.result!.mergedWith(details);
      }
    });
  }

  // adding, the button can't add the same books again meanwhile
  bool _adding = false;

  Future<void> _addAll() async {
    final found = _books.where((e) => e.canBeAdded).toList();
    if (found.isEmpty || _adding) return;
    setState(() => _adding = true);
    try {
      await _add(found);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _add(List<_ScannedBook> found) async {
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;
    final addDate = DateTime.now();

    final books = [
      for (final scanned in found)
        Book(
          title: scanned.result!.title,
          subtitle: scanned.result!.subtitle,
          author: scanned.result!.authors.join(', '),
          pages: scanned.result!.pages,
          publisher: scanned.result!.publisher,
          publicationYear: scanned.result!.publicationYear,
          isbn: normalizeISBN(scanned.isbn) ?? scanned.isbn,
          status: _target.status,
          bookFormat: defaultBookFormat,
          readings: List<Reading>.empty(growable: true),
          tags: newBookTags(
            defaultTags,
            isManga: scanned.result!.isManga,
            wanted: _goesToWanted(scanned),
          ),
          dateAdded: addDate,
          dateModified: addDate,
          description: scanned.result!.description,
          titleReading: scanned.result!.titleReading,
          authorReading: scanned.result!.authorReading,
          label: scanned.result!.series,
          publicationDate: scanned.result!.publicationDate,
          classification: scanned.result!.classification,
        ),
    ];

    final ids = await bookCubit.importAdditionalBooks(books);
    if (ids.isNotEmpty) {
      BookCubit.added.value = books.last.copyWith(id: ids.last);
    }
    await ScanInbox.remove(found.map((e) => e.isbn));
    if (!mounted) return;

    setState(() => _books.removeWhere(found.contains));

    // the covers are downloaded like the covers of imported books
    BackupGeneral.showRestoreMissingCoversDialog(
        context: context, bookIDs: ids);
  }

  // e.g. a book that wasn't found is added from the search
  Future<void> _addOne(_ScannedBook book) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLScreen(
          status: _target.status,
          isbn: book.isbn,
          wanted: _goesToWanted(book),
        ),
      ),
    );
    // added there: done with
    await _markIfInLibrary(book, reload: true);
  }

  void _retry(_ScannedBook book) {
    setState(() => book.state = _ScanState.lookingUp);
    _checkAndLookUp(book);
  }

  // e.g. scanned by mistake: not kept for later either
  void _removeBook(_ScannedBook book) {
    final index = _books.indexOf(book);
    final kept = ScanInbox.entries.value;
    final keptAt = kept.indexWhere((e) => e.isbn == book.isbn);
    final entry = keptAt < 0 ? null : kept[keptAt];
    setState(() => _books.remove(book));
    ScanInbox.remove([book.isbn]);

    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${LocaleKeys.scan_removed_from_list.tr()}\n'
            '${book.result?.title ?? 'ISBN ${book.isbn}'}'),
        // the action is offered for a while, not until it's swiped away
        persist: false,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: LocaleKeys.undo.tr(),
          onPressed: () => _putBack(book, index, entry, keptAt),
        ),
      ));
  }

  void _putBack(_ScannedBook book, int index, InboxEntry? entry, int keptAt) {
    if (entry != null) {
      ScanInbox.restore(
          InboxEntry(entry.isbn, entry.scannedAt, wanted: book.wanted), keptAt);
    }
    // scanned again meanwhile
    if (!mounted || _books.any((e) => e.isbn == book.isbn)) return;
    setState(() => _books.insert(index.clamp(0, _books.length), book));
    // it was let go of while it was looked up
    if (book.state == _ScanState.lookingUp) _retry(book);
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

  @override
  Widget build(BuildContext context) {
    final foundCount = _books.where((e) => e.canBeAdded).length;
    final isLookingUp = _books.any((e) => e.state == _ScanState.lookingUp);

    // scanned books not added are kept for later, or let go, when leaving
    final canLeave = widget.fromInbox || _notAdded.isEmpty;

    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: _buildScaffold(context, foundCount, isLookingUp),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    int foundCount,
    bool isLookingUp,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fromInbox
              ? LocaleKeys.scan_inbox.tr()
              : LocaleKeys.bulk_scan.tr(),
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.fromInbox)
            Expanded(
              flex: 2,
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
          Expanded(
            flex: 3,
            child: _books.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(widget.fromInbox
                        ? LocaleKeys.scan_inbox_empty.tr()
                        : LocaleKeys.bulk_scan_hint.tr()),
                  )
                : ListView(
                    children: [for (final book in _books) _buildRow(book)],
                  ),
          ),
        ],
      ),
      // a snack bar is shown above it
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              DropdownButton<ShelfTab>(
                value: _target,
                onChanged: (value) {
                  if (value != null) _setTarget(value);
                },
                items: [
                  for (final tab in ShelfTab.values)
                    DropdownMenuItem(
                      value: tab,
                      child: Text(tab.title),
                    ),
                ],
              ),
              const Spacer(),
              FilledButton(
                // the books found, while the others are looked up
                onPressed: foundCount == 0 || _adding ? null : _addAll,
                child: Text(
                  LocaleKeys.add_books_count.tr(args: ['$foundCount']),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(_ScannedBook book) {
    final result = book.result;

    final String title;
    final String subtitle;
    switch (book.state) {
      case _ScanState.lookingUp:
        title = 'ISBN ${book.isbn}';
        subtitle = LocaleKeys.looking_up_book.tr();
        break;
      case _ScanState.found:
        title = [result!.title, result.subtitle]
            .whereType<String>()
            .where((e) => e.isNotEmpty)
            .join(' ');
        subtitle = result.authors.join(', ');
        break;
      case _ScanState.notFound:
        title = 'ISBN ${book.isbn}';
        subtitle = LocaleKeys.bulk_scan_not_found.tr();
        break;
      case _ScanState.failed:
        title = 'ISBN ${book.isbn}';
        subtitle = LocaleKeys.scan_kept_offline.tr();
        break;
      case _ScanState.inLibrary:
        title = 'ISBN ${book.isbn}';
        subtitle = LocaleKeys.in_library.tr();
        break;
      case _ScanState.wanted:
        title = 'ISBN ${book.isbn}';
        subtitle = LocaleKeys.wanted_book_in_library.tr();
        break;
    }

    final done =
        book.state == _ScanState.inLibrary || book.state == _ScanState.wanted;
    return ListTile(
      dense: true,
      enabled: !done,
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
          [
            if (!done && _goesToWanted(book)) ShelfTab.wanted.title,
            if (subtitle.isNotEmpty) subtitle,
          ].join(' · '),
          maxLines: 3,
          overflow: TextOverflow.ellipsis),
      onTap: book.state == _ScanState.notFound
          ? () => _addOne(book)
          : book.state == _ScanState.failed
              ? () => _retry(book)
              : null,
      trailing: IconButton(
        tooltip: LocaleKeys.remove_from_list.tr(),
        icon: const Icon(Icons.close),
        onPressed: () => _removeBook(book),
      ),
    );
  }
}
