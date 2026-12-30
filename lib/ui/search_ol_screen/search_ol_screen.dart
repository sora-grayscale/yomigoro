import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/ui/search_ol_screen/widgets/edition_card.dart';
import 'package:openreads/ui/search_ol_screen/widgets/quick_add.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:openreads/main.dart';
import 'package:openreads/core/helpers/library_lookup.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/cross_platform/alert_dialog.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/open_library_search_bloc/open_library_search_bloc.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/book_cubit.dart' show SearchAddition;
import 'package:openreads/ui/search_ol_screen/widgets/search_batch_sheet.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/model/ol_edition_result.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/ol_search_result.dart';
import 'package:openreads/resources/japanese_book_service.dart';
import 'package:openreads/resources/japanese_book_search.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/logic/diary/diary_lookup.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/title_names.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/ui/add_book_screen/add_book_screen.dart';
import 'package:openreads/ui/barcode_scanner_screen/barcode_scanner_screen.dart';
import 'package:openreads/ui/common/keyboard_dismissable.dart';
import 'package:openreads/ui/search_ol_editions_screen/search_ol_editions_screen.dart';
import 'package:openreads/ui/search_ol_screen/widgets/widgets.dart';

enum _JapaneseSearchFailedChoice { searchOpenLibrary, tryAgain, keepForLater }

class SearchOLScreen extends StatefulWidget {
  const SearchOLScreen({
    super.key,
    this.scan = false,
    required this.status,
    this.isbn,
    this.query,
    this.fallbackQuery,
    this.wanted = false,
    this.ndlSearch,
    this.quickSearch,
    this.titleNames,
  });

  final NDLSearchService? ndlSearch;
  final JapaneseQuickSearch? quickSearch;

  /// Replaced in tests
  final TitleNames? titleNames;
  final bool scan;
  final BookStatus status;

  // a book added from the wanted books gets the tag ほしい
  final bool wanted;

  // an ISBN to look up at once, e.g. of a book scanned to check the library
  final String? isbn;

  // words to search for at once, e.g. the title of a book shared from
  // another app
  final String? query;

  // words to search for when [isbn] isn't found
  final String? fallbackQuery;

  @override
  State<SearchOLScreen> createState() => _SearchOLScreenState();
}

class _SearchOLScreenState extends State<SearchOLScreen>
    with AutomaticKeepAliveClientMixin {
  /// Where a book found goes, until another place is chosen for one: then
  /// the next ones go there too
  late ShelfTab _target = widget.wanted && widget.status == BookStatus.forLater
      ? ShelfTab.wanted
      : ShelfTab.values.firstWhere((e) => e.status == widget.status);

  String? _newBookTags(List<String> defaultTags, {bool isManga = false}) =>
      newBookTags(
        defaultTags,
        isManga: isManga,
        wanted: _target == ShelfTab.wanted,
      );

  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  static const _previewKey = 'japanSearchTitlePreview';
  bool _onlinePreview = HydratedBloc.storage.read(_previewKey) == true;
  Timer? _typingTimer;
  String _typed = '';
  List<_TitleSuggestion> _suggestions = const [];

  void _stopTyping({bool submitting = false}) {
    _typingTimer?.cancel();
    _typingTimer = null;
    if (!submitting) _quickSearch.cancelPreview();
    _suggestions = const [];
  }

  void _onTyping({bool force = false}) {
    final value = _searchController.value;
    final text = value.composing.isCollapsed ? value.text.trim() : '';
    if (!force && text == _typed) return;
    _typed = text;
    final hadSuggestions = _suggestions.isNotEmpty;
    _stopTyping();
    final type =
        _getOLSearchTypeEnum(context.read<OpenLibrarySearchBloc>().state);
    if ((type != OLSearchType.general && type != OLSearchType.title) ||
        !NDLSearchService.isJapaneseQuery(text) ||
        foldTitle(SearchQuery.parse(text).core).runes.length < 2) {
      if (hadSuggestions) setState(() {});
      return;
    }

    void showTitles() {
      final recent =
          _ndlSearch?.items.take(50).map((item) => item.result).toSet() ??
              <NDLSearchResult>{};
      final books = _quickSearch.titleSuggestions(text, recent: recent);
      if (hadSuggestions || books.isNotEmpty) {
        setState(() => _suggestions = [
              for (final book in books)
                _TitleSuggestion(book, recent.contains(book)),
            ]);
      }
    }

    showTitles();
    if (!_onlinePreview) return;
    _typingTimer = Timer(_quickSearch.previewDelay, () async {
      if (!mounted ||
          !_onlinePreview ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final timer = _typingTimer;
      await _quickSearch.previewTitle(text);
      if (mounted && identical(timer, _typingTimer)) showTitles();
    });
  }

  Future<void> _configurePreview() async {
    final enabled = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(LocaleKeys.title_preview.tr()),
        content: Text(LocaleKeys.title_preview_description.tr()),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(LocaleKeys.cancel.tr())),
          FilledButton(
              onPressed: () => Navigator.pop(context, !_onlinePreview),
              child: Text((_onlinePreview
                      ? LocaleKeys.preview_off
                      : LocaleKeys.preview_on)
                  .tr())),
        ],
      ),
    );
    if (!mounted || enabled == null) return;
    setState(() => _onlinePreview = enabled);
    if (!enabled || _typed != _searchTerm) _onTyping(force: true);
    await HydratedBloc.storage.write(_previewKey, enabled);
  }

  int offset = 0;
  final _pageSize = 10;
  String? _searchTerm;
  int? numberOfResults;
  int searchTimestamp = 0;

  // a newer search makes the results of a slower ISBN lookup obsolete
  int _isbnSearchId = 0;

  // Japanese keyword searches use NDL Search, its results are shown with
  // the Open Library list items made from them
  final _ndlResults = Map<OLSearchResultDoc, NDLSearchResult>.identity();

  // the user chose Open Library after NDL Search couldn't be reached
  String? _openLibrarySearchTerm;

  // the first results of an NDL Search search, and which request the
  // next ones come from when scrolling down
  NDLRankedSearch? _ndlSearch;
  late final _quickSearch = widget.quickSearch ?? JapaneseQuickSearch();
  late final _ndlService = widget.ndlSearch ?? NDLSearchService();
  late final _bookSearch = JapaneseBookSearch(_ndlService, _quickSearch,
      // not when lookups there are turned off
      names: widget.titleNames ?? TitleNames(allowed: DiaryLookup.load));

  // what the books shown were searched by, when not the words typed
  String? _fullName;
  String? _fullText;
  bool _missingVolume = false;
  Map<String, String> _sources = const {};
  bool _ndlUnavailable = false;
  List<NDLSearchResult> _preview = const [];
  final _ndlShown = <String>{};

  // the library, to tell results that are in it already
  // an Open Library result has the ISBNs of all its editions
  Set<String> _libraryISBNs = const {};
  StreamSubscription<List<Book>>? _librarySubscription;

  bool _inLibrary(Iterable<String>? isbns) =>
      isbns != null && hasAnyISBN(_libraryISBNs, isbns);
  NDLSearchToken? _ndlToken;
  String? _ndlTokenKey;
  Future<JapaneseMatches?>? _ndlPending;
  // the block of 100 results to fetch when scrolling further
  int _ndlNextBlock = 2;
  // the search was stopped with the cancel button
  bool _ndlStopped = false;
  // changes when the list is about to show another search, so the
  // answers of the previous one aren't written to the screen
  int _ndlGeneration = 0;

  // what the search is doing while the user waits, null when it's done
  final _ndlStatus = ValueNotifier<NDLSearchStatus?>(null);

  // the user asked to search loosely or by author when nothing was found
  NDLSearchMode? _ndlModeChosen;

  bool searchActivated = false;
  bool _searchingISBN = false;
  bool _searchingISBNError = false;

  late final _pagingController = PagingController<int, OLSearchResultDoc>(
    fetchPage: (pageKey) => _fetchPage(pageKey),
    getNextPageKey: (state) =>
        state.lastPageIsEmpty ? null : state.nextIntPageKey,
  );

  void _saveNoEdition({
    required String title,
    String? subtitle,
    required String author,
    int? firstPublishYear,
    int? pagesMedian,
    int? cover,
    List<String>? isbn,
    String? olid,
  }) {
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    final book = Book(
      title: title,
      subtitle: subtitle,
      author: author,
      status: _target.status,
      favourite: false,
      pages: pagesMedian,
      isbn: (isbn != null && isbn.isNotEmpty) ? isbn[0] : null,
      olWorkId: Book.parseOLWorkId(olid),
      originalPublicationYear: firstPublishYear,
      bookFormat: defaultBookFormat,
      readings: List<Reading>.empty(growable: true),
      tags: _newBookTags(defaultTags),
      dateAdded: DateTime.now(),
      dateModified: DateTime.now(),
    );

    context.read<EditBookCubit>().setBook(book);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddBookScreen(
          fromOpenLibrary: true,
          coverOpenLibraryID: cover,
          work: olid,
        ),
      ),
    );
  }

  void _saveEdition({
    required OLEditionResult result,
    required int? cover,
    String? work,
    String? authors,
  }) {
    if (!mounted) return;

    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    final addDate = DateTime.now();

    final book = Book(
      title: result.title!,
      subtitle: result.subtitle,
      author: authors ?? '',
      pages: result.numberOfPages,
      publisher: (result.publishers?.isNotEmpty ?? false)
          ? result.publishers![0]
          : null,
      status: _target.status,
      favourite: false,
      isbn: (result.isbn13 != null && result.isbn13!.isNotEmpty)
          ? result.isbn13![0]
          : (result.isbn10 != null && result.isbn10!.isNotEmpty)
              ? result.isbn10![0]
              : null,
      olWorkId: Book.parseOLWorkId(work),
      olEditionId: Book.parseOLEditionId(result.key),
      language: result.languageCode,
      publicationYear: int.tryParse(result.year ?? ''),
      bookFormat: result.physicalFormat ?? defaultBookFormat,
      readings: List<Reading>.empty(growable: true),
      tags: _newBookTags(defaultTags),
      dateAdded: addDate,
      dateModified: addDate,
    );

    context.read<EditBookCubit>().setBook(book);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddBookScreen(
          fromOpenLibrary: true,
          fromOpenLibraryEdition: true,
          work: work,
          coverOpenLibraryID: cover,
        ),
      ),
    );
  }

  Book _editionBook(NDLSearchResult result, String? isbn,
      {ShelfTab? quickTarget}) {
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    final addDate = DateTime.now();

    return Book(
      title: result.title,
      subtitle: result.subtitle,
      author: result.authors.join(', '),
      pages: result.pages,
      publisher: result.publisher,
      publicationYear: result.publicationYear,
      isbn: isbn != null ? normalizeISBN(isbn) ?? isbn : null,
      status: (quickTarget ?? _target).status,
      favourite: false,
      bookFormat: defaultBookFormat,
      readings: List<Reading>.empty(growable: true),
      tags: quickTarget != null
          ? newBookTags(defaultTags.where((tag) => tag != wantTag).toList(),
              isManga: result.isManga, wanted: quickTarget == ShelfTab.wanted)
          : _newBookTags(defaultTags, isManga: result.isManga),
      dateAdded: addDate,
      dateModified: addDate,
      description: result.description,
      titleReading: result.titleReading,
      authorReading: result.authorReading,
      label: result.series,
      publicationDate: result.publicationDate,
      classification: result.classification,
    );
  }

  List<String> _covers(NDLSearchResult result, String? isbn) => [
        if (result.coverUrl != null) result.coverUrl!,
        if (isbn != null) OpenBDService.getHanmotoCoverUrl(isbn),
        if (isbn != null) OpenLibraryService.getCoverUrlByISBN(isbn),
      ];

  void _saveNDLResult({
    required NDLSearchResult result,
    required String? isbn,
    Future<NDLSearchResult?>? moreDetails,
    Future<NDLSearchResult?>? editionDetails,
  }) {
    final book = _editionBook(result, isbn);
    context.read<EditBookCubit>().setBook(book);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddBookScreen(
          fromOpenLibrary: true,
          // NDL Search no longer provides covers, Hanmoto has most covers
          // of Japanese books and Open Library has some
          coverUrls: _covers(result, isbn),
          moreDetails: moreDetails,
          editionDetails: editionDetails,
        ),
      ),
    );
  }

  /// [canKeep] for a book with an ISBN, as words aren't kept for later
  Future<_JapaneseSearchFailedChoice?> _askWhenJapaneseSearchFailed(
      {required bool canKeep}) {
    Widget action(_JapaneseSearchFailedChoice choice, String label) {
      void onPressed() => Navigator.of(context).pop(choice);

      return Platform.isIOS
          ? CupertinoDialogAction(onPressed: onPressed, child: Text(label))
          : TextButton(onPressed: onPressed, child: Text(label));
    }

    return showDialog<_JapaneseSearchFailedChoice>(
      context: context,
      builder: (context) => buildPlatformSpecificAlertDialog(
        title: Text(LocaleKeys.japanese_book_search_failed.tr()),
        content: Text(LocaleKeys.japanese_book_search_failed_description.tr()),
        actions: [
          action(
            _JapaneseSearchFailedChoice.searchOpenLibrary,
            LocaleKeys.search_open_library.tr(),
          ),
          action(
            _JapaneseSearchFailedChoice.tryAgain,
            LocaleKeys.try_again.tr(),
          ),
          // e.g. at a bookshop with no signal
          if (canKeep)
            action(
              _JapaneseSearchFailedChoice.keepForLater,
              LocaleKeys.keep_for_later.tr(),
            ),
        ],
      ),
    );
  }

  Future<List<OLSearchResultDoc>> _fetchPage(int pageKey) async {
    final searchTimestampSaved = ++searchTimestamp;

    // Open Library often has only romanized titles of Japanese books
    final searchTerm = _searchTerm;
    if (searchTerm != null &&
        searchTerm != _openLibrarySearchTerm &&
        NDLSearchService.isJapaneseQuery(searchTerm)) {
      return _fetchNDLPage(
        pageKey,
        searchTerm,
        searchTimestampSaved,
        _ndlGeneration,
      );
    }
    _leaveNDLSearch(stop: true);

    try {
      if (_searchTerm == null) return [];

      final newItems = await OpenLibraryService().getResults(
        query: _searchTerm!,
        offset: (pageKey - 1) * _pageSize,
        limit: _pageSize,
        searchType: _getOLSearchTypeEnum(
          context.read<OpenLibrarySearchBloc>().state,
        ),
      );

      if (!mounted || searchTimestamp != searchTimestampSaved) return [];

      setState(() {
        numberOfResults = newItems.numFound;
      });

      return newItems.docs;
    } catch (error) {
      if (!mounted || searchTimestamp != searchTimestampSaved) return [];
      rethrow;
    }
  }

  NDLSearchMode get _ndlMode {
    final chosen = _ndlModeChosen;
    if (chosen != null) return chosen;
    final searchType = _getOLSearchTypeEnum(
      context.read<OpenLibrarySearchBloc>().state,
    );
    return searchType == OLSearchType.title
        ? NDLSearchMode.title
        : searchType == OLSearchType.author
            ? NDLSearchMode.author
            : NDLSearchMode.general;
  }

  final _savingISBNs = <String>{};
  final _addedISBNs = <String>{};
  String? _addedQuery;

  Future<NDLSearchResult?>? _pendingEdition(String isbn) =>
      _ndlPending?.then((search) {
        if (search == null) return null;
        for (final item in search.items) {
          if (item.result.isbn == isbn) return item.result;
        }
        return null;
      });

  SearchAddition _prepareAddition(NDLSearchResult result, String isbn,
      {required ShelfTab target, required bool supplement}) {
    final book = _editionBook(result, isbn, quickTarget: target);
    // Backfilling a shelf must not count earlier reads towards today's goal,
    // but a book being read is begun today, as when it's added by hand.
    if (target == ShelfTab.inProgress) {
      final now = DateTime.now();
      book.readings
          .add(Reading(startDate: DateTime(now.year, now.month, now.day)));
    }
    final pending = supplement ? _pendingEdition(isbn) : null;
    Future<Book?> enrich() async {
      final details = await OpenBDService().getBookByISBN(isbn: isbn);
      final edition = await pending;
      if (details == null && edition == null) return null;
      var merged = result;
      if (edition != null) merged = merged.mergedWith(edition);
      if (details != null) merged = merged.mergedWith(details);
      return book.copyWith(
        subtitle: merged.subtitle,
        pages: merged.pages,
        publisher: merged.publisher,
        publicationYear: merged.publicationYear,
        description: merged.description,
        titleReading: merged.titleReading,
        authorReading: merged.authorReading,
        label: merged.series,
        publicationDate: merged.publicationDate,
        classification: merged.classification,
      );
    }

    return SearchAddition(
        book, _covers(result, isbn), supplement ? enrich : null);
  }

  void _notify(ScaffoldMessengerState messenger, String text,
      {SnackBarAction? action}) {
    if (!messenger.mounted) return;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
          action: action,
          persist: false,
          duration: const Duration(seconds: 6)));
  }

  Future<void> _quickAdd(NDLSearchResult result,
      {required bool supplement, required ShelfTab target}) async {
    final isbn = normalizeISBN(result.isbn!)!;
    if (_savingISBNs.contains(isbn) || _inLibrary([isbn])) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final shelf = bookCubit;
    final query = _searchController.text;
    final job =
        _prepareAddition(result, isbn, target: target, supplement: supplement);
    setState(() {
      _savingISBNs.add(isbn);
      _target = target;
    });
    try {
      final saved = await shelf.addSearchBook(job.book, job.covers, job.enrich);
      if (saved == null) {
        _notify(messenger, LocaleKeys.book_already_in_library.tr());
        return;
      }
      if (mounted) {
        _libraryISBNs = {..._libraryISBNs, isbn};
        _addedISBNs.add(isbn);
        if (_searchController.text == query) _addedQuery = query;
      }
      final message = quickAddedLabel(target);
      final title =
          [job.book.title, job.book.subtitle].whereType<String>().join(' ');
      _notify(messenger, '$message\n$title',
          action: SnackBarAction(
              label: LocaleKeys.undo.tr(),
              onPressed: () async {
                try {
                  if (await shelf.undoSearchAdd(saved)) {
                    if (mounted) setState(() => _addedISBNs.remove(isbn));
                    return;
                  }
                } catch (_) {
                  // The book is still on the shelf.
                }
                _notify(messenger, LocaleKeys.undo_add_failed.tr());
              }));
    } catch (_) {
      _notify(messenger, LocaleKeys.quick_add_failed.tr());
    } finally {
      if (mounted) setState(() => _savingISBNs.remove(isbn));
    }
  }

  bool _eligible(NDLSearchResult book) =>
      book.isbn != null &&
      isISBN(book.isbn!) &&
      book.title.trim().isNotEmpty &&
      book.authors.any((name) => name.trim().isNotEmpty);

  // Only offer the current search, never a stale preview or a hidden page.
  Iterable<NDLSearchResult> _batchCandidates() sync* {
    if (!searchActivated ||
        !_isNDLSearch ||
        _searchingISBN ||
        _suggestions.isNotEmpty) {
      return;
    }
    final results = _ndlResults.isEmpty ? _preview : _ndlResults.values;
    final seen = <String>{};
    for (final book in results) {
      if (!_eligible(book)) continue;
      final isbn = normalizeISBN(book.isbn!)!;
      if (seen.add(isbn) &&
          !_libraryISBNs.contains(isbn) &&
          !_savingISBNs.contains(isbn)) {
        yield book;
      }
    }
  }

  Future<void> _chooseBatch() async {
    final books = _batchCandidates().toList();
    if (books.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final sources = _sources;
    final messenger = ScaffoldMessenger.of(context);
    final shelf = bookCubit;
    final query = _searchController.text;
    var requested = 0;
    final saved = await showModalBottomSheet<List<Book>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      builder: (_) => SearchBatchSheet(
        books: books,
        target: _target,
        save: (selected, target) {
          requested = selected.length;
          if (mounted) setState(() => _target = target);
          return shelf.addSearchBatch([
            for (final result in selected)
              _prepareAddition(result, normalizeISBN(result.isbn!)!,
                  target: target, supplement: sources.containsKey(result.isbn)),
          ]);
        },
      ),
    );
    if (saved == null) return;
    if (saved.isEmpty) {
      _notify(messenger, LocaleKeys.book_already_in_library.tr());
      return;
    }
    final isbns = isbnKeysOf(saved);
    if (mounted) {
      setState(() {
        _libraryISBNs = {..._libraryISBNs, ...isbns};
        _addedISBNs.addAll(isbns);
        if (_searchController.text == query) _addedQuery = query;
      });
    }
    final skipped = requested - saved.length;
    _notify(
        messenger,
        [
          LocaleKeys.search_added_count.tr(args: ['${saved.length}']),
          if (skipped > 0) LocaleKeys.batch_skipped.tr(args: ['$skipped']),
        ].join('\n'),
        action: SnackBarAction(
            label: LocaleKeys.undo.tr(),
            onPressed: () async {
              try {
                if (await shelf.undoSearchBatch(saved)) {
                  if (mounted) setState(() => _addedISBNs.removeAll(isbns));
                  return;
                }
              } catch (_) {
                // The transaction rolled back.
              }
              _notify(messenger, LocaleKeys.undo_add_failed.tr());
            }));
  }

  Widget _matchCard(NDLSearchResult book) =>
      _editionTile(book, _sources[book.isbn]);

  Widget _editionTile(NDLSearchResult book, String? source,
      {bool suggestion = false}) {
    final isbn = book.isbn;
    final supplement = source != null && isbn != null;
    final eligible = _eligible(book);
    return EditionCard(
      key: isbn == null ? null : ValueKey(isbn),
      book: book,
      source: source ?? 'NDL',
      owned: isbn != null && _inLibrary([isbn]),
      saving: isbn != null && _savingISBNs.contains(normalizeISBN(isbn)),
      cover: source == null && !suggestion && isbn != null
          ? OpenBDService.getHanmotoCoverUrl(isbn)
          : null,
      target: _target,
      onAdd: eligible
          ? (target) => _quickAdd(book, supplement: supplement, target: target)
          : null,
      onEdit: () {
        if (suggestion) {
          FocusManager.instance.primaryFocus?.unfocus();
          _typingTimer?.cancel();
          _typingTimer = null;
          _quickSearch.cancelPreview();
        }
        _saveNDLResult(
          result: book,
          isbn: isbn,
          moreDetails:
              supplement ? OpenBDService().getBookByISBN(isbn: isbn) : null,
          editionDetails:
              supplement && !suggestion ? _pendingEdition(isbn) : null,
        );
      },
    );
  }

  Future<List<OLSearchResultDoc>> _fetchNDLPage(
    int pageKey,
    String searchTerm,
    int searchTimestampSaved,
    int generation,
  ) async {
    bool stale() =>
        !mounted ||
        searchTimestamp != searchTimestampSaved ||
        generation != _ndlGeneration;

    if (pageKey > 1) return _fetchMoreNDL(searchTerm, stale);

    // a new search stops the one in progress; the same search again
    // waits for its answers instead of asking NDL Search again
    final key = '$_ndlMode/$searchTerm';
    var token = _ndlToken;
    var pending = _ndlPending;
    if (key != _ndlTokenKey ||
        token == null ||
        token.cancelled ||
        pending == null) {
      _ndlToken?.cancel();
      final newToken = NDLSearchToken();
      token = newToken;
      _ndlToken = newToken;
      _ndlTokenKey = key;
      _ndlStatus.value = const NDLSearchStatus.searching();
      _preview = const [];
      _sources = const {};
      _fullName = null;
      _fullText = null;
      _missingVolume = false;
      pending = _bookSearch.search(
        text: searchTerm,
        mode: _ndlMode,
        token: newToken,
        onPreview: (matches) {
          if (!mounted ||
              newToken.cancelled ||
              !identical(newToken, _ndlToken)) {
            return;
          }
          setState(() {
            _sources = matches.sources;
            _fullName = matches.fullName;
            _fullText = matches.fullText;
            _missingVolume = matches.missingVolume;
            _preview = matches.items
                .where((e) => e.base > 0 || _sources.containsKey(e.result.isbn))
                .take(6)
                .map((e) => e.result)
                .toList();
          });
        },
        onStatus: (status) {
          if (mounted && identical(newToken, _ndlToken)) {
            _ndlStatus.value = status;
          }
        },
      );
      _ndlPending = pending;
    }

    final search = await pending;
    if (identical(pending, _ndlPending)) _ndlPending = null;
    if (mounted && identical(token, _ndlToken)) _ndlStatus.value = null;
    if (stale()) return [];
    if (token.cancelled) {
      // Stopping the wait keeps the books the user can already open.
      if (!identical(token, _ndlToken)) return [];
      setState(() => _ndlStopped = true);
      return _ndlItems(_preview);
    }

    if (search == null) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) {
        throw Exception('NDL Search could not be reached');
      }
      final choice = await _askWhenJapaneseSearchFailed(canKeep: false);
      if (stale()) return [];

      if (choice == _JapaneseSearchFailedChoice.tryAgain) {
        return _fetchNDLPage(
          pageKey,
          searchTerm,
          searchTimestampSaved,
          generation,
        );
      } else if (choice == _JapaneseSearchFailedChoice.searchOpenLibrary) {
        _openLibrarySearchTerm = searchTerm;
        return _fetchPage(pageKey);
      }
      // nothing was found out: a button to try again, not no results
      throw Exception('NDL Search could not be reached');
    }

    setState(() {
      _sources = search.sources;
      _fullName = search.fullName;
      _fullText = search.fullText;
      _missingVolume = search.missingVolume;
      _ndlUnavailable = search.ndl == null;
      _ndlSearch = search.ndl;
      _ndlNextBlock = 2;
      numberOfResults = max(search.ndl?.total ?? 0, search.items.length);
    });
    return _ndlItems(search.items.map((e) => e.result));
  }

  // the next 100 results when scrolling past the ones shown
  Future<List<OLSearchResultDoc>> _fetchMoreNDL(
    String searchTerm,
    bool Function() stale,
  ) async {
    final search = _ndlSearch;
    final next = search?.next;
    if (search == null || next == null) return [];

    // a block can have only books already shown, e.g. the other copies of
    // one book: go on to the next block instead of stopping there
    while (true) {
      final block = _ndlNextBlock;
      // NDL Search returns only the first 500 results
      if ((block - 1) * NDLSearchService.blockSize >= min(search.total, 500)) {
        return [];
      }

      final more = await _ndlService.searchMore(
        query: searchTerm,
        params: next,
        block: block,
        token: _ndlToken,
      );
      if (stale() || !identical(search, _ndlSearch)) return [];
      // the list shows an error with a button to try again
      if (more == null) throw Exception('NDL Search could not be reached');
      _ndlNextBlock = block + 1;

      final items = _ndlItems(more.map((e) => e.result));
      if (items.isNotEmpty) setState(() {});
      if (items.isNotEmpty || more.isEmpty) return items;
    }
  }

  // results not shown yet, as the list items of the search screen
  List<OLSearchResultDoc> _ndlItems(Iterable<NDLSearchResult> results) {
    final items = <OLSearchResultDoc>[];
    for (final result in results) {
      if (!_ndlShown.add(NDLSearchService.resultKey(result))) continue;

      final item = OLSearchResultDoc(
        title: result.title,
        subtitle: result.subtitle,
        authorName: result.authors,
        firstPublishYear: result.publicationYear,
        medianPages: result.pages,
      );
      _ndlResults[item] = result;
      items.add(item);
    }
    return items;
  }

  // the list is about to show another search; [stop] also stops the
  // NDL Search in progress, when the next search doesn't use it
  void _leaveNDLSearch({bool stop = false}) {
    _ndlGeneration++;
    _sources = const {};
    _fullName = null;
    _fullText = null;
    _missingVolume = false;
    _ndlUnavailable = false;
    _preview = const [];
    if (!stop) return;
    _ndlToken?.cancel();
    _ndlToken = null;
    _ndlTokenKey = null;
    _ndlPending = null;
    _ndlStatus.value = null;
  }

  void _searchNDLAgain(NDLSearchMode mode) {
    _leaveNDLSearch();
    setState(() {
      _ndlModeChosen = mode;
      _ndlStopped = false;
    });
    numberOfResults = null;
    _ndlResults.clear();
    _ndlShown.clear();
    _ndlSearch = null;
    _pagingController.refresh();
  }

  /// Whether [text] was meant as an ISBN, though maybe a wrong one
  static bool _likeISBN(String text) =>
      isISBN(text) || RegExp(r'^[\d０-９xX\s\-‐-―−ー－]+$').hasMatch(text.trim());

  // [asWords] searches the text as words, also before the search type
  // set for it is in the bloc's state
  void _startNewSearch({bool asWords = false}) {
    if (_searchController.text.trim().isEmpty) return;
    // a title typed after the ISBN of another book
    if (!asWords &&
        context.read<OpenLibrarySearchBloc>().state is OpenLibrarySearchISBN &&
        !_likeISBN(_searchController.text)) {
      _searchWords(_searchController.text);
      return;
    }
    _typed = _searchController.text.trim();
    _stopTyping(submitting: true);
    _leaveNDLSearch();

    numberOfResults = null;
    _ndlResults.clear();
    _ndlShown.clear();
    _ndlSearch = null;
    _ndlModeChosen = null;
    _ndlStopped = false;
    _openLibrarySearchTerm = null;

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searchingISBNError = false;
      _searchingISBN = false;
      searchActivated = true;
    });

    _isbnSearchId++;
    searchTimestamp++;

    // an ISBN typed in another search type is also looked up as an ISBN,
    // so Japanese books are found in NDL Search and openBD
    // (the search type is kept, so the next title isn't searched as an ISBN)
    final text = _searchController.text;
    if (!asWords &&
        (context.read<OpenLibrarySearchBloc>().state is OpenLibrarySearchISBN ||
            isISBN(text))) {
      _leaveNDLSearch(stop: true);
      _searchByISBN(normalizeISBN(text) ?? text.replaceAll('-', '').trim());
    } else {
      _searchTerm = text.trim();

      _pagingController.refresh();
    }
  }

  void _searchByISBN(String isbn) async {
    final searchId = ++_isbnSearchId;
    bool isObsolete() => !mounted || searchId != _isbnSearchId;

    setState(() {
      _searchingISBNError = false;
      _searchingISBN = true;
    });

    // NDL Search and openBD have much better data for Japanese books than
    // Open Library, which is searched as before if they don't have the book
    if (NDLSearchService.isJapaneseISBN(isbn)) {
      final lookup = await JapaneseBookService().lookupISBN(isbn: isbn);
      if (isObsolete()) return;

      final book = lookup.book;
      if (book != null) {
        setState(() {
          searchActivated = false;
        });

        _saveNDLResult(
          result: book,
          isbn: isbn,
          moreDetails: lookup.moreDetails,
        );
        return;
      }

      // Open Library often has only romanized titles of Japanese books,
      // so it's only used if the user wants to
      if (lookup.failed) {
        final choice = await _askWhenJapaneseSearchFailed(canKeep: true);
        if (isObsolete()) return;

        if (choice == _JapaneseSearchFailedChoice.tryAgain) {
          _searchByISBN(isbn);
          return;
        } else if (choice == _JapaneseSearchFailedChoice.keepForLater) {
          // the screen is closed at once, it's saved meanwhile
          ScanInbox.add([isbn], wanted: _target == ShelfTab.wanted);
          if (!mounted) return;
          snackbarKey.currentState
            ?..hideCurrentSnackBar()
            ..showSnackBar(
                SnackBar(content: Text(LocaleKeys.kept_for_later.tr())));
          if (ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop();
          }
          return;
        } else if (choice != _JapaneseSearchFailedChoice.searchOpenLibrary) {
          setState(() {
            _searchingISBN = false;
            _searchingISBNError = true;
          });
          return;
        }
      }
    }

    OLEditionResult? edition;
    try {
      edition = await OpenLibraryService().getEditionByISBN(isbn: isbn);
    } catch (error) {
      // no connection, shown as no results
    }
    if (isObsolete()) return;

    final authorKeys = List<String>.empty(growable: true);
    for (final author in edition?.authors ?? []) {
      if (author.key != null) authorKeys.add(author.key!);
    }

    // many editions have no authors, they are only listed in the work
    final workKey = edition?.works != null && edition!.works!.isNotEmpty
        ? edition.works![0].key
        : null;
    if (authorKeys.isEmpty && workKey != null) {
      try {
        final work = await OpenLibraryService().getWork(workKey);
        authorKeys.addAll(work.authorKeys ?? []);
      } catch (error) {
        // the book can still be added without authors
      }
    }

    final authors = List<String>.empty(growable: true);
    for (final authorKey in authorKeys) {
      final authorResult = await OpenLibraryService().getAuthor(key: authorKey);

      if (authorResult?.name != null) {
        authors.add(authorResult!.name!);
      }
    }

    if (isObsolete()) return;

    if (edition != null) {
      setState(() {
        searchActivated = false;
      });

      _saveEdition(
        result: edition,
        cover: edition.covers != null && edition.covers!.isNotEmpty
            ? edition.covers![0]
            : null,
        work: edition.works != null && edition.works!.isNotEmpty
            ? edition.works![0].key
            : null,
        authors: authors.join(', '),
      );
    } else if (isbn == widget.isbn && _searchFallback()) {
      // searching by the title instead
    } else {
      setState(() {
        _searchingISBN = false;
        _searchingISBNError = true;
      });
    }
  }

  bool _fallbackSearched = false;

  bool get _isSharedTitle {
    final text = _searchController.text.trim();
    return text.isNotEmpty &&
        (text == widget.query?.trim() || text == widget.fallbackQuery?.trim());
  }

  // the book of an ISBN that wasn't found, by its title
  bool _searchFallback() {
    final query = widget.fallbackQuery?.trim();
    if (_fallbackSearched || query == null || query.isEmpty) return false;
    _fallbackSearched = true;
    _searchWords(query);
    return true;
  }

  void _searchWords(String query) {
    context
        .read<OpenLibrarySearchBloc>()
        .add(const OpenLibrarySearchSetGeneral());
    _searchController.text = query;
    _startNewSearch(asWords: true);
  }

  void _startScanner() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      errorSnackBar(LocaleKeys.action_not_supported_on_platform_error.tr());
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    _stopTyping();

    // the search type is kept, for the next title typed
    final isbn = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerScreen()),
    );

    if (!mounted) return;

    if (isbn != null) _searchISBN(isbn);
  }

  void _searchISBN(String isbn) {
    _leaveNDLSearch(stop: true);
    setState(() {
      _searchingISBNError = false;
      searchActivated = true;
      _searchController.text = isbn;
    });

    searchTimestamp++;
    numberOfResults = null;
    _searchTerm = isbn;
    _searchByISBN(isbn);
  }

  OLSearchType _getOLSearchTypeEnum(OpenLibrarySearchState state) {
    if (state is OpenLibrarySearchGeneral) {
      return OLSearchType.general;
    } else if (state is OpenLibrarySearchAuthor) {
      return OLSearchType.author;
    } else if (state is OpenLibrarySearchTitle) {
      return OLSearchType.title;
    } else if (state is OpenLibrarySearchISBN) {
      return OLSearchType.isbn;
    } else {
      return OLSearchType.general;
    }
  }

  Future<void> _changeSearchType(OLSearchType value) async {
    final openLibrarySearchBloc = context.read<OpenLibrarySearchBloc>();
    if (_getOLSearchTypeEnum(openLibrarySearchBloc.state) == value) {
      // The same chip also returns from a loose or author fallback.
      _startNewSearch();
      return;
    }
    _stopTyping();
    final changed = openLibrarySearchBloc.stream.first;

    switch (value) {
      case OLSearchType.author:
        openLibrarySearchBloc.add(const OpenLibrarySearchSetAuthor());
        break;
      case OLSearchType.title:
        openLibrarySearchBloc.add(const OpenLibrarySearchSetTitle());
        break;
      case OLSearchType.isbn:
        openLibrarySearchBloc.add(const OpenLibrarySearchSetISBN());
        break;
      default:
        openLibrarySearchBloc.add(const OpenLibrarySearchSetGeneral());
        break;
    }

    final state = await changed;
    if (!mounted || _getOLSearchTypeEnum(state) != value) return;
    // a title there is waited to be replaced by an ISBN
    if (value == OLSearchType.isbn && !_likeISBN(_searchController.text)) {
      return;
    }
    _startNewSearch();
  }

  // Used when search results are empty
  void _addBookManually() {
    FocusManager.instance.primaryFocus?.unfocus();

    final searchType = _getOLSearchTypeEnum(
      context.read<OpenLibrarySearchBloc>().state,
    );
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    final text = _searchController.text;
    final isbnSearch =
        isISBN(text) || searchType == OLSearchType.isbn && _likeISBN(text);
    // a shared book that wasn't found keeps both its ISBN and its title
    final sharedISBN = widget.isbn != null &&
        isbnSearch &&
        (normalizeISBN(text) ?? text) ==
            (normalizeISBN(widget.isbn!) ?? widget.isbn);
    final sharedTitle = widget.fallbackQuery ?? widget.query;

    final book = Book(
      title: searchType == OLSearchType.title || _isSharedTitle
          ? text
          : sharedISBN && sharedTitle != null
              ? sharedTitle
              : '',
      author: searchType == OLSearchType.author ? text : '',
      status: _target.status,
      isbn: isbnSearch
          ? normalizeISBN(text) ?? text
          : _isSharedTitle
              ? widget.isbn
              : null,
      bookFormat: defaultBookFormat,
      readings: List<Reading>.empty(growable: true),
      tags: _newBookTags(defaultTags),
      dateAdded: DateTime.now(),
      dateModified: DateTime.now(),
    );

    context.read<EditBookCubit>().setBook(book);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AddBookScreen(fromOpenLibrary: true),
      ),
    );
  }

  void _onChooseEditionPressed(OLSearchResultDoc item) {
    final editions = item.editionKey;
    if (editions == null || editions.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLEditionsScreen(
          status: _target.status,
          wanted: _target == ShelfTab.wanted,
          editions: editions,
          title: item.title ?? '',
          subtitle: item.subtitle,
          author: (item.authorName != null && item.authorName!.isNotEmpty)
              ? item.authorName!.join(', ')
              : '',
          pagesMedian: item.medianPages,
          isbn: item.isbn,
          olid: item.key,
          firstPublishYear: item.firstPublishYear,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onTyping);
    _librarySubscription = bookCubit.allBooks.listen((books) {
      if (mounted) setState(() => _libraryISBNs = isbnKeysOf(books));
    });
    if (widget.scan) {
      // the screen has to be there before another is opened on it
      WidgetsBinding.instance.addPostFrameCallback((_) => _startScanner());
    }

    final isbn = widget.isbn;
    if (isbn != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchISBN(isbn);
      });
    } else if (widget.query?.trim().isNotEmpty == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchWords(widget.query!.trim());
      });
    }
  }

  @override
  void dispose() {
    _stopTyping();
    _librarySubscription?.cancel();
    _ndlToken?.cancel();
    if (widget.quickSearch == null) _quickSearch.close();
    _ndlStatus.dispose();
    _searchFocus.dispose();
    _searchController.dispose();
    _pagingController.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final canChooseBatch = _batchCandidates().take(2).length == 2;

    return KeyboardDismissible(
      child: Scaffold(
        appBar: AppBar(
          title: _addedISBNs.isEmpty
              ? Text(LocaleKeys.add_search.tr(),
                  style: const TextStyle(fontSize: 18))
              : ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchController,
                  builder: (_, value, __) {
                    final count = LocaleKeys.search_added_count
                        .tr(args: ['${_addedISBNs.length}']);
                    if (value.text.isEmpty || value.text != _addedQuery) {
                      return Text(count,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16));
                    }
                    return TextButton.icon(
                      onPressed: _clearQuery,
                      icon: const Icon(Icons.manage_search_rounded),
                      label: Text(LocaleKeys.search_next.tr(),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    );
                  },
                ),
          actions: [
            IconButton(
              tooltip: LocaleKeys.title_preview.tr(),
              isSelected: _onlinePreview,
              onPressed: _configurePreview,
              icon: const Icon(Icons.bolt_outlined),
              selectedIcon: const Icon(Icons.bolt_rounded),
            ),
            if (Platform.isAndroid || Platform.isIOS)
              IconButton(
                tooltip: LocaleKeys.scan_barcode.tr(),
                onPressed: _startScanner,
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
          ],
        ),
        body: Column(
          children: [
            _buildSearchField(context),
            _buildSearchTypeChips(),
            const SizedBox(height: 6),
            if (_suggestions.isNotEmpty)
              Expanded(
                  child: ListView(
                children: [
                  for (final entry in _suggestions)
                    _editionTile(
                        entry.book, entry.fromNDL ? null : 'Japan Search',
                        suggestion: true),
                ],
              ))
            else ...[
              if (canChooseBatch)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (numberOfResults != null &&
                            !_ndlUnavailable &&
                            _ndlSearch?.truncated != true)
                          Text(LocaleKeys.books_found.plural(numberOfResults!),
                              style: Theme.of(context).textTheme.labelMedium),
                        TextButton.icon(
                          icon: const Icon(Icons.checklist_rounded),
                          onPressed: _chooseBatch,
                          label: Text(LocaleKeys.batch_choose.tr()),
                        )
                      ]),
                ),
              if (_ndlUnavailable ||
                  _ndlSearch?.truncated == true ||
                  !canChooseBatch)
                _buildNumberOfResults(),
              // while waiting it's right above the books
              if (_ndlResults.isNotEmpty) _searchedOtherwise(waiting: false),
              if (!searchActivated)
                Expanded(child: Builder(builder: _searchHint))
              else
                Expanded(
                  child: _searchingISBN
                      ? _buildFirstPageProgressIndicator(context)
                      : _searchingISBNError
                          ? _buildNoItemsFoundIndicator()
                          : _buildSearchResults(),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Scrollbar _buildSearchResults() {
    return Scrollbar(
      child: PagingListener(
        controller: _pagingController,
        builder: (context, state, fetchNextPage) =>
            PagedListView<int, OLSearchResultDoc>(
          state: state,
          fetchNextPage: fetchNextPage,
          builderDelegate: PagedChildBuilderDelegate<OLSearchResultDoc>(
            firstPageErrorIndicatorBuilder: (_) => Center(
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.refresh),
                label: Text(LocaleKeys.try_again.tr()),
                onPressed: _pagingController.refresh,
              ),
            ),
            firstPageProgressIndicatorBuilder: (_) =>
                _buildFirstPageProgressIndicator(context),
            newPageProgressIndicatorBuilder: (_) =>
                _isNDLSearch && (_ndlSearch?.next == null || _ndlStopped)
                    ? const SizedBox.shrink()
                    : _buildNewPageProgressIndicator(context),
            noItemsFoundIndicatorBuilder: (_) => _isNDLSearch
                ? _buildNDLNotFound(noResults: true)
                : _buildNoItemsFoundIndicator(),
            noMoreItemsIndicatorBuilder: (_) => _isNDLSearch
                ? _buildNDLNotFound(noResults: false)
                : const SizedBox(),
            itemBuilder: (context, item, index) => _buildResultCard(item),
          ),
        ),
      ),
    );
  }

  Widget _buildFirstPageProgressIndicator(BuildContext context) {
    final hasBooks = _preview.isNotEmpty;
    return Align(
      alignment: hasBooks ? Alignment.topCenter : Alignment.center,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasBooks)
              const LinearProgressIndicator()
            else if (Platform.isIOS)
              CupertinoActivityIndicator(
                radius: 20,
                color: Theme.of(context).colorScheme.primary,
              )
            else
              LoadingAnimationWidget.staggeredDotsWave(
                color: Theme.of(context).colorScheme.primary,
                size: 42,
              ),
            ValueListenableBuilder<NDLSearchStatus?>(
              valueListenable: _ndlStatus,
              builder: (context, status, _) => status == null
                  ? const SizedBox()
                  : NDLSearchWaiting(
                      status: status,
                      onCancel: () {
                        _ndlToken?.cancel();
                        _ndlStatus.value = null;
                      },
                    ),
            ),
            if (hasBooks) _searchedOtherwise(waiting: true),
            for (final result in _preview) _matchCard(result),
          ],
        ),
      ),
    );
  }

  bool get _isNDLSearch {
    final term = _searchTerm;
    return term != null &&
        term != _openLibrarySearchTerm &&
        NDLSearchService.isJapaneseQuery(term);
  }

  // when the book isn't in the results: search loosely, by author, or
  // add it by hand
  Widget _buildNDLNotFound({required bool noResults}) {
    final mode = _ndlMode;
    final theme = Theme.of(context);
    if (_ndlStopped) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              LocaleKeys.ndl_search_stopped.tr(),
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () {
                _searchNDLAgain(_ndlMode);
              },
              child: Text(LocaleKeys.try_again.tr()),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            noResults
                ? LocaleKeys.no_search_results.tr()
                : LocaleKeys.book_not_in_results.tr(),
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.center,
          ),
          if (_ndlSearch?.truncated == true) ...[
            const SizedBox(height: 8),
            Text(
              LocaleKeys.ndl_too_many_results.tr(),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (mode != NDLSearchMode.fuzzy)
                FilledButton.tonal(
                  onPressed: () => _searchNDLAgain(NDLSearchMode.fuzzy),
                  child: Text(LocaleKeys.search_loosely.tr()),
                ),
              if (mode != NDLSearchMode.author)
                FilledButton.tonal(
                  onPressed: () => _searchNDLAgain(NDLSearchMode.author),
                  child: Text(LocaleKeys.search_as_author.tr()),
                ),
              OutlinedButton(
                onPressed: _addBookManually,
                child: Text(LocaleKeys.add_manually.tr()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(OLSearchResultDoc item) {
    final ndlResult = _ndlResults[item];
    if (ndlResult != null) return _matchCard(ndlResult);

    return Builder(builder: (context) {
      return BookCardOL(
        title: item.title ?? '',
        subtitle: item.subtitle,
        author: (item.authorName != null && item.authorName!.isNotEmpty)
            ? item.authorName!.join(', ')
            : '',
        coverKey: item.coverEditionKey,
        editions: item.editionKey,
        pagesMedian: item.medianPages,
        firstPublishYear: item.firstPublishYear,
        owned: _inLibrary(item.isbn),
        onAddBookPressed: () => _saveNoEdition(
          title: item.title ?? '',
          subtitle: item.subtitle,
          author: (item.authorName != null && item.authorName!.isNotEmpty)
              ? item.authorName!.join(', ')
              : '',
          pagesMedian: item.medianPages,
          isbn: item.isbn,
          olid: item.key,
          firstPublishYear: item.firstPublishYear,
          cover: item.coverI,
        ),
        onChooseEditionPressed: () => _onChooseEditionPressed(item),
      );
    });
  }

  Center _buildNoItemsFoundIndicator() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(
              cornerRadius,
            ),
            onTap: _addBookManually,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Text(
                    LocaleKeys.no_search_results.tr(),
                    style: const TextStyle(
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    LocaleKeys.click_to_add_book_manually.tr(),
                    style: const TextStyle(
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Center _buildNewPageProgressIndicator(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Platform.isIOS
            ? CupertinoActivityIndicator(
                radius: 20,
                color: Theme.of(context).colorScheme.primary,
              )
            : LoadingAnimationWidget.staggeredDotsWave(
                color: Theme.of(context).colorScheme.primary,
                size: 42,
              ),
      ),
    );
  }

  // tells when the books aren't of the very words typed
  Widget _searchedOtherwise({required bool waiting}) {
    final full = _fullName, text = _fullText;
    final notes = [
      if (full != null) LocaleKeys.search_full_name.tr(args: [full]),
      if (_missingVolume)
        // not said to be missing while a catalog hasn't told
        waiting || _ndlUnavailable
            ? LocaleKeys.search_volume_not_yet.tr()
            : LocaleKeys.search_missing_volume.tr(),
    ];
    if (notes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(notes.join('\n'),
                style: Theme.of(context).textTheme.bodyMedium),
          ),
          // the national bibliography was asked only for the words typed
          if (text != null && !waiting)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _searchWords(text),
              child: Text(LocaleKeys.search_full_more.tr(args: [text])),
            ),
        ],
      ),
    );
  }

  Widget _buildNumberOfResults() {
    if (_ndlUnavailable) {
      return TextButton.icon(
        onPressed: () => _searchNDLAgain(_ndlMode),
        icon: const Icon(Icons.refresh),
        label: Text(
            '${LocaleKeys.japanese_book_search_failed.tr()} · ${LocaleKeys.try_again.tr()}'),
      );
    }
    if (_isNDLSearch && _ndlSearch?.truncated == true) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text(
          LocaleKeys.ndl_too_many_results.tr(),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final count = numberOfResults;
    if (count == null || count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(LocaleKeys.books_found.plural(count),
              style: Theme.of(context).textTheme.labelMedium)),
    );
  }

  Widget _searchHint(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 32),
      child: Column(children: [
        CircleAvatar(
            radius: 30,
            backgroundColor: theme.colorScheme.secondaryContainer,
            foregroundColor: theme.colorScheme.onSecondaryContainer,
            child: const Icon(Icons.local_library_outlined, size: 30)),
        const SizedBox(height: 14),
        Text(LocaleKeys.search_edition_hint.tr(),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ]),
    );
  }

  Widget _buildSearchTypeChips() =>
      BlocBuilder<OpenLibrarySearchBloc, OpenLibrarySearchState>(
        builder: (context, state) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(children: [
                for (final type in const [
                  OLSearchType.general,
                  OLSearchType.title,
                  OLSearchType.author,
                  OLSearchType.isbn
                ])
                  Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: OLSearchTypeChip(
                          searchType: type,
                          activeSearchType: _getOLSearchTypeEnum(state),
                          onSelected: _changeSearchType)),
              ]),
            )),
      );

  Widget _buildSearchField(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Row(children: [
        Expanded(
            child: TextField(
          controller: _searchController,
          focusNode: _searchFocus,
          keyboardType: TextInputType.name,
          maxLength: 99,
          autofocus: true,
          textInputAction: TextInputAction.search,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _startNewSearch(),
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: InputDecoration(
            hintText: LocaleKeys.book_query_hint.tr(),
            counterText: '',
            filled: true,
            fillColor: colors.surfaceContainerHighest,
            enabledBorder: border,
            border: border,
            focusedBorder: border.copyWith(
                borderSide: BorderSide(color: colors.primary, width: 1.5)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _searchController,
              builder: (_, value, __) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: LocaleKeys.clear_field.tr(),
                      icon: const Icon(Icons.cancel_rounded, size: 20),
                      onPressed: _clearQuery),
            ),
          ),
        )),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: _startNewSearch,
          tooltip: LocaleKeys.search.tr(),
          icon: const Icon(Icons.search_rounded, size: 26),
          style: IconButton.styleFrom(minimumSize: const Size.square(52)),
        ),
      ]),
    );
  }

  void _clearQuery() {
    _addedQuery = null;
    _searchController.clear();
    _leaveNDLSearch(stop: true);
    _isbnSearchId++;
    searchTimestamp++;
    setState(() {
      searchActivated = false;
      _searchTerm = null;
      _ndlSearch = null;
      _ndlModeChosen = null;
      numberOfResults = null;
      _searchingISBN = false;
      _searchingISBNError = false;
    });
    _searchFocus.requestFocus();
  }
}

class _TitleSuggestion {
  const _TitleSuggestion(this.book, this.fromNDL);
  final NDLSearchResult book;
  final bool fromNDL;
}
