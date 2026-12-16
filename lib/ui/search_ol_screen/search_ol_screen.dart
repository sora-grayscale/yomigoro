import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:openreads/core/helpers/search_text.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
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
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/ui/add_book_screen/add_book_screen.dart';
import 'package:openreads/ui/add_book_screen/widgets/widgets.dart';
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
  });

  final NDLSearchService? ndlSearch;
  final JapaneseQuickSearch? quickSearch;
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
  String? _newBookTags(List<String> defaultTags, {bool isManga = false}) =>
      newBookTags(
        defaultTags,
        isManga: isManga,
        wanted: widget.wanted && widget.status == BookStatus.forLater,
      );

  final _searchController = TextEditingController();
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
  late final _bookSearch = JapaneseBookSearch(_ndlService, _quickSearch);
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
    required List<String> editions,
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
      status: widget.status,
      favourite: false,
      pages: pagesMedian,
      isbn: (isbn != null && isbn.isNotEmpty) ? isbn[0] : null,
      olid: (olid != null) ? olid.replaceAll('/works/', '') : null,
      publicationYear: firstPublishYear,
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
      status: widget.status,
      favourite: false,
      isbn: (result.isbn13 != null && result.isbn13!.isNotEmpty)
          ? result.isbn13![0]
          : (result.isbn10 != null && result.isbn10!.isNotEmpty)
              ? result.isbn10![0]
              : null,
      olid: (result.key != null) ? result.key!.replaceAll('/books/', '') : null,
      publicationYear: int.tryParse(result.publishDate ?? ''),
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

  void _saveNDLResult({
    required NDLSearchResult result,
    required String? isbn,
    Future<NDLSearchResult?>? moreDetails,
    Future<NDLSearchResult?>? editionDetails,
  }) {
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    final addDate = DateTime.now();

    final book = Book(
      title: result.title,
      subtitle: result.subtitle,
      author: result.authors.join(', '),
      pages: result.pages,
      publisher: result.publisher,
      publicationYear: result.publicationYear,
      isbn: isbn != null ? normalizeISBN(isbn) ?? isbn : null,
      status: widget.status,
      favourite: false,
      bookFormat: defaultBookFormat,
      readings: List<Reading>.empty(growable: true),
      tags: _newBookTags(defaultTags, isManga: result.isManga),
      dateAdded: addDate,
      dateModified: addDate,
      description: result.description,
      titleReading: result.titleReading,
      authorReading: result.authorReading,
      label: result.series,
      publicationDate: result.publicationDate,
    );

    context.read<EditBookCubit>().setBook(book);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddBookScreen(
          fromOpenLibrary: true,
          // NDL Search no longer provides covers, Hanmoto has most covers
          // of Japanese books and Open Library has some
          coverUrls: [
            if (result.coverUrl != null) result.coverUrl!,
            if (isbn != null) OpenBDService.getHanmotoCoverUrl(isbn),
            if (isbn != null) OpenLibraryService.getCoverUrlByISBN(isbn),
          ],
          moreDetails: moreDetails,
          editionDetails: editionDetails,
        ),
      ),
    );
  }

  Future<_JapaneseSearchFailedChoice?> _askWhenJapaneseSearchFailed() {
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

  Widget _matchCard(NDLSearchResult book) {
    final source = _sources[book.isbn];
    if (source == null) return _buildNDLResultCard(book);
    return _editionTile(book, source);
  }

  Widget _editionTile(NDLSearchResult book, String source,
      {bool suggestion = false, bool fromNDL = false}) {
    final isbn = book.isbn!;
    return ListTile(
      key: ValueKey(isbn),
      title: Text([book.title, book.subtitle].whereType<String>().join(' ')),
      subtitle: Text('${book.authors.join('、')}\n$source · $isbn'),
      trailing: Icon(_inLibrary([isbn]) ? Icons.check_circle : Icons.add),
      onTap: () {
        // Reuse the keyword request instead of queueing another NDL lookup.
        if (suggestion) {
          FocusManager.instance.primaryFocus?.unfocus();
          _typingTimer?.cancel();
          _typingTimer = null;
          _quickSearch.cancelPreview();
          if (fromNDL) {
            _saveNDLResult(result: book, isbn: isbn);
            return;
          }
        }
        final pending = suggestion ? null : _ndlPending;
        _saveNDLResult(
          result: book,
          isbn: isbn,
          moreDetails: OpenBDService().getBookByISBN(isbn: isbn),
          editionDetails: pending?.then((search) {
            if (search == null) return null;
            for (final item in search.items) {
              if (item.result.isbn == isbn) return item.result;
            }
            return null;
          }),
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
      final choice = await _askWhenJapaneseSearchFailed();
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
      return [];
    }

    setState(() {
      _sources = search.sources;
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

  // [asWords] searches the text as words, also before the search type
  // set for it is in the bloc's state
  void _startNewSearch({bool asWords = false}) {
    if (_searchController.text.trim().isEmpty) return;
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
        final choice = await _askWhenJapaneseSearchFailed();
        if (isObsolete()) return;

        if (choice == _JapaneseSearchFailedChoice.tryAgain) {
          _searchByISBN(isbn);
          return;
        } else if (choice == _JapaneseSearchFailedChoice.keepForLater) {
          // the screen is closed at once, it's saved meanwhile
          ScanInbox.add([isbn], wanted: widget.wanted);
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
    context.read<OpenLibrarySearchBloc>().add(const OpenLibrarySearchSetISBN());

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
    if (mounted && _getOLSearchTypeEnum(state) == value) _startNewSearch();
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
    final isbnSearch = searchType == OLSearchType.isbn || isISBN(text);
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
      status: widget.status,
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
    FocusManager.instance.primaryFocus?.unfocus();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLEditionsScreen(
          status: widget.status,
          wanted: widget.wanted,
          editions: item.editionKey!,
          title: item.title!,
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
      _startScanner();
    }

    final isbn = widget.isbn;
    if (isbn != null) {
      context
          .read<OpenLibrarySearchBloc>()
          .add(const OpenLibrarySearchSetISBN());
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
    _searchController.dispose();
    _pagingController.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return KeyboardDismissible(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            LocaleKeys.add_search.tr(),
            style: const TextStyle(fontSize: 18),
          ),
          actions: [
            IconButton(
              tooltip: LocaleKeys.title_preview.tr(),
              isSelected: _onlinePreview,
              onPressed: _configurePreview,
              icon: const Icon(Icons.bolt_outlined),
              selectedIcon: const Icon(Icons.bolt),
            ),
            Opacity(
              opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
              child: IconButton(
                tooltip: LocaleKeys.scan_barcode.tr(),
                onPressed: _startScanner,
                icon: const FaIcon(FontAwesomeIcons.camera, size: 18),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            _buildSearchField(context),
            _buildSearchTypeChips(),
            _buildDivider(),
            if (_suggestions.isNotEmpty)
              Expanded(
                  child: ListView(
                children: [
                  for (final entry in _suggestions)
                    _editionTile(
                        entry.book, entry.fromNDL ? 'NDL' : 'Japan Search',
                        suggestion: true, fromNDL: entry.fromNDL),
                ],
              ))
            else ...[
              _buildNumberOfResults(),
              if (searchActivated)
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
                _buildNewPageProgressIndicator(context),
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
          editions: item.editionKey ?? const [],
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

  Builder _buildNDLResultCard(NDLSearchResult result) {
    final isbn = result.isbn;

    // the publisher and series tell e.g. a paperback apart from the hardcover
    final details = [
      result.subtitle,
      if (result.edition != null &&
          !(result.subtitle ?? '').contains(result.edition!))
        result.edition,
      [result.publisher, result.series].whereType<String>().join(' · '),
    ].whereType<String>().where((e) => e.isNotEmpty);

    return Builder(builder: (context) {
      return BookCardOL(
        title: result.title,
        subtitle: details.isNotEmpty ? details.join('\n') : null,
        author: result.authors.join(', '),
        coverKey: null,
        customCoverUrl:
            isbn != null ? OpenBDService.getHanmotoCoverUrl(isbn) : null,
        editions: null,
        pagesMedian: result.pages,
        firstPublishYear: result.publicationYear,
        owned: _inLibrary([if (isbn != null) isbn]),
        onAddBookPressed: () => _saveNDLResult(result: result, isbn: isbn),
        onChooseEditionPressed: () {},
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
    return (numberOfResults != null && numberOfResults! != 0)
        ? Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$numberOfResults ${LocaleKeys.results_lowercase.tr()}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          )
        : const SizedBox();
  }

  Padding _buildDivider() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Divider(height: 3),
    );
  }

  Padding _buildSearchTypeChips() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: BlocBuilder<OpenLibrarySearchBloc, OpenLibrarySearchState>(
          builder: (context, state) {
            return Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < 4; i++)
                  OLSearchTypeChip(
                    searchType: OLSearchType.values[i],
                    activeSearchType: _getOLSearchTypeEnum(state),
                    onSelected: _changeSearchType,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Padding _buildSearchField(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 10, 5),
      child: Row(
        children: [
          Expanded(
            child: BookTextField(
              controller: _searchController,
              hintText: LocaleKeys.book_query_hint.tr(),
              keyboardType: TextInputType.name,
              maxLength: 99,
              autofocus: true,
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _startNewSearch(),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _startNewSearch,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(cornerRadius),
                ),
              ),
              child: Text(
                LocaleKeys.search.tr(),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleSuggestion {
  const _TitleSuggestion(this.book, this.fromNDL);
  final NDLSearchResult book;
  final bool fromNDL;
}
