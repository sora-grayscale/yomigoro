import 'dart:io';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show KeepAliveParentDataMixin;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/incoming_cards.dart';
import 'package:openreads/core/helpers/incoming_text.dart';
import 'package:openreads/core/helpers/shared_book_text.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/diary_screen/diary_screen.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/ja/release_notes.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/ui/add_book_screen/add_book_screen.dart';
import 'package:openreads/ui/books_screen/books_screen.dart';
import 'package:openreads/ui/display_screen/display_screen.dart';
import 'package:openreads/ui/friends_screen/card_sync_trigger.dart';
import 'package:openreads/ui/friends_screen/friends_screen.dart';
import 'package:openreads/ui/friends_screen/reading_cards_sheet.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/ui/bulk_scan_screen/bulk_scan_screen.dart';
import 'package:openreads/ui/library_check_screen/library_check_screen.dart';
import 'package:openreads/ui/release_notes_screen/release_notes_screen.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';
import 'package:openreads/ui/search_page/search_page.dart';
import 'package:openreads/ui/settings_screen/settings_screen.dart';
import 'package:openreads/ui/statistics_screen/statistics_screen.dart';

import 'widgets/widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int currentPageIndex = 0;

  late double appBarHeight;

  void openSortFilterSheet() {
    FocusManager.instance.primaryFocus?.unfocus();

    if (Platform.isIOS) {
      showCupertinoModalBottomSheet(
        context: context,
        expand: false,
        builder: (_) {
          return const SortBottomSheet();
        },
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return const SortBottomSheet();
        },
      );
    }
  }

  void goToDisplayScreen() {
    FocusManager.instance.primaryFocus?.unfocus();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            DisplayScreen(library: bookCubit.allBooksNow ?? const []),
      ),
    );
  }

  void goToSettingsScreen() {
    FocusManager.instance.primaryFocus?.unfocus();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SettingsScreen(),
      ),
    );
  }

  // the pages of the navigation bar
  static const _booksPage = 0;
  static const _diaryPage = 1;
  static const _friendsPage = 2;
  static const _statisticsPage = 3;

  /// The tab of the shelf shown
  ShelfTab _tab() => context
      .read<BookListsOrderCubit>()
      .state
      .at(context.read<BooksTabIndexCubit>().state);

  static ShelfTab _watchTab(BuildContext context) => context
      .watch<BookListsOrderCubit>()
      .state
      .at(context.watch<BooksTabIndexCubit>().state);

  /// Where the book being added goes: the tab shown, unless another was
  /// chosen for it
  ShelfTab _addTo = ShelfTab.read;

  // a book added to the wanted books is wanted
  bool get _addingWanted => _addTo == ShelfTab.wanted;

  BookStatus _getStatusForNewBook() => _addTo.status;

  void _setEmptyBookForEditScreen() {
    final status = _getStatusForNewBook();
    final defaultBookFormat = context.read<DefaultBooksFormatCubit>().state;

    final book = Book.empty(status: status, bookFormat: defaultBookFormat);
    if (_addingWanted) book.tags = wantTag;
    context.read<EditBookCubit>().setBook(book);
  }

  String get _pageTitle {
    switch (currentPageIndex) {
      case _diaryPage:
        return LocaleKeys.diary.tr();
      case _friendsPage:
        return LocaleKeys.friends.tr();
      case _statisticsPage:
        return LocaleKeys.statistics.tr();
      default:
        return LocaleKeys.bookshelf.tr();
    }
  }

  void _goToSearchInUserBooksPage() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SearchPage()),
    );
  }

  /// The books given up have no tab unless it's put there in the settings
  void _goToUnfinished() {
    context.read<BooksTabIndexCubit>().setTab(ShelfTab.unfinished);
    context.read<BookListsOrderCubit>().visit(ShelfTab.unfinished);
  }

  List<PopupMenuEntry<void>> _menu() {
    final unfinished = context
            .read<BookListsOrderCubit>()
            .state
            .shown
            .contains(ShelfTab.unfinished)
        ? 0
        : (bookCubit.allBooksNow ?? const <Book>[])
            .where((e) => e.status == BookStatus.unfinished)
            .length;

    return [
      if (_tab() != ShelfTab.wanted)
        PopupMenuItem(
          onTap: openSortFilterSheet,
          child: Text(LocaleKeys.sort_filter.tr()),
        ),
      if (unfinished > 0)
        PopupMenuItem(
          onTap: _goToUnfinished,
          child: Text(LocaleKeys.shelf_unfinished.tr(args: ['$unfinished'])),
        ),
      PopupMenuItem(
        onTap: goToDisplayScreen,
        child: Text(LocaleKeys.display.tr()),
      ),
      PopupMenuItem(
        onTap: goToSettingsScreen,
        child: Text(LocaleKeys.settings.tr()),
      ),
    ];
  }

  Future<void> _onFabPressed() async {
    _addTo = _tab();
    final tabs = context.read<BookListsOrderCubit>().state.shown;

    Widget buildSheet(BuildContext sheet) {
      void choose(VoidCallback action) {
        if (ModalRoute.of(sheet)?.isCurrent == true) {
          Navigator.pop(sheet, action);
        }
      }

      return SingleChildScrollView(
        child: AddBookSheet(
          tabs: tabs,
          tab: _addTo,
          onTab: (tab) => _addTo = tab,
          addManually: () => choose(_addBookManually),
          searchInOpenLibrary: () => choose(_searchInOpenLibrary),
          scanBarcode: () => choose(_scanBarcode),
          checkLibrary: () => choose(_checkLibrary),
          bulkScan: () => choose(_bulkScan),
          openInbox: () => choose(_openInbox),
        ),
      );
    }

    final action = Platform.isIOS
        ? await showCupertinoModalBottomSheet<VoidCallback>(
            context: context,
            expand: false,
            builder: buildSheet,
          )
        : await showModalBottomSheet<VoidCallback>(
            context: context,
            backgroundColor: Colors.transparent,
            isScrollControlled: true,
            useSafeArea: true,
            builder: buildSheet,
          );
    if (mounted) action?.call();
  }

  // the shelf goes along, for a book added to be seen where it was put
  void _showAdded() {
    final book = BookCubit.added.value;
    if (book == null) return;
    final tab = ShelfTab.of(book);
    final tabs = context.read<BookListsOrderCubit>();
    context.read<BooksTabIndexCubit>().setTab(tab);
    // a book is never added to where it can't be seen
    if (!tabs.state.shown.contains(tab)) tabs.visit(tab);
  }

  void _addBookManually() {
    _setEmptyBookForEditScreen();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AddBookScreen(),
      ),
    );
  }

  void _searchInOpenLibrary() {
    _setEmptyBookForEditScreen();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLScreen(
          status: _getStatusForNewBook(),
          wanted: _addingWanted,
        ),
      ),
    );
  }

  void _scanBarcode() {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      errorSnackBar(LocaleKeys.action_not_supported_on_platform_error.tr());
      return;
    }

    _setEmptyBookForEditScreen();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchOLScreen(
          scan: true,
          status: _getStatusForNewBook(),
          wanted: _addingWanted,
        ),
      ),
    );
  }

  void _bulkScan() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BulkScanScreen(
          status: _getStatusForNewBook(),
          wanted: _addingWanted,
        ),
      ),
    );
  }

  // the books scanned to be added later, e.g. with no signal
  void _openInbox() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const BulkScanScreen(
          status: BookStatus.forLater,
          fromInbox: true,
        ),
      ),
    );
  }

  void _checkLibrary() {
    _setEmptyBookForEditScreen();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LibraryCheckScreen(
          status: _getStatusForNewBook(),
          wanted: _addingWanted,
        ),
      ),
    );
  }

  // the bars go while a long list is scrolled down
  final _barsHidden = BarsHidden();

  @override
  void dispose() {
    BookCubit.added.removeListener(_showAdded);
    _barsHidden.dispose();
    super.dispose();
  }

  @override
  void initState() {
    appBarHeight = AppBar().preferredSize.height;

    super.initState();
    ReleaseNotes.load();
    BookCubit.added.addListener(_showAdded);

    // reading cards opened from another app, also while on the welcome
    // screen they wait for this one
    WidgetsBinding.instance.addPostFrameCallback((_) {
      IncomingCards.listen(
        (bytes) async {
          final context = navigatorKey.currentContext;
          if (context != null) await importCardBytes(context, bytes);
        },
        () => errorSnackBar(LocaleKeys.card_not_a_card.tr()),
      );
      // a book's page shared from the Amazon app or a browser
      IncomingText.listen(_addSharedBook);
    });
  }

  Future<void> _addSharedBook(String text, String? subject) async {
    // the book being edited would be replaced by the shared one
    if (AddBookScreen.openCount > 0) {
      errorSnackBar(LocaleKeys.shared_book_finish_editing.tr());
      return;
    }
    final book = parseSharedText(text, subject: subject);
    if (book.isEmpty) {
      errorSnackBar(LocaleKeys.shared_book_not_found.tr());
      return;
    }
    final context = navigatorKey.currentContext;
    if (context == null) return;

    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SharedBookSheet(book: book, onAdd: _searchSharedBook),
    );
  }

  // the book by its ISBN, else by its title, on top of the screen that's
  // open; the search screen sets the book to edit when one is picked
  void _searchSharedBook(SharedBook book, bool wanted) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    if (AddBookScreen.openCount > 0) {
      errorSnackBar(LocaleKeys.shared_book_finish_editing.tr());
      return;
    }

    navigator.push(
      MaterialPageRoute(
        builder: (context) => SearchOLScreen(
          status: BookStatus.forLater,
          wanted: wanted,
          isbn: book.isbn,
          query: book.isbn == null ? book.title : null,
          fallbackQuery: book.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, themeState) {
        if (themeState is SetThemeState) {
          AppTheme.init(themeState, context);

          return BlocBuilder<SelectedBooksCubit, List<int>>(
              builder: (context, list) {
            return CardSyncTrigger(
                child: PopScope(
              canPop: list.isEmpty && currentPageIndex == _booksPage,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) {
                  return;
                }

                if (currentPageIndex == _booksPage) {
                  context.read<SelectedBooksCubit>().resetSelection();
                } else {
                  _barsHidden.show();
                  setState(() {
                    currentPageIndex = _booksPage;
                  });
                }
              },
              child: Scaffold(
                extendBodyBehindAppBar: true,
                resizeToAvoidBottomInset: true,
                // a long press still held on the shelf when the page was
                // changed doesn't bring the selection to another page
                appBar: list.isNotEmpty && currentPageIndex == _booksPage
                    ? _buildMultiSelectAppBar(context, list)
                    : HidingAppBar(
                        hidden: _barsHidden,
                        child: _buildAppBar(context),
                      ),
                floatingActionButton: _buildFAB(context, themeState, list),
                body: NotificationListener<ScrollNotification>(
                  onNotification: _barsHidden.onScroll,
                  child: BarsScope(
                    hidden: _barsHidden,
                    child: _buildScaffoldBody(),
                  ),
                ),
                bottomNavigationBar: FoldingBar(
                  hidden: _barsHidden,
                  child: HomeNavigationBar(
                    currentIndex: currentPageIndex,
                    onTap: (index) {
                      context.read<SelectedBooksCubit>().resetSelection();
                      _barsHidden.show();
                      if (index == currentPageIndex) return _toTop();
                      setState(() {
                        currentPageIndex = index;
                      });
                    },
                  ),
                ),
              ),
            ));
          });
        } else {
          return const SizedBox();
        }
      },
    );
  }

  // the shelf is kept while another page is shown: coming back, it's at
  // the tab and scroll of before
  // in the order of the bar at the bottom
  Widget _buildScaffoldBody() => KeptPages(
        index: currentPageIndex,
        pages: const [
          BooksScreen(),
          DiaryScreen(),
          FriendsScreen(),
          StatisticsScreen(),
        ],
      );

  /// The page shown is chosen again: to its top, as pages are left where
  /// they were
  void _toTop() {
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll == null || !scroll.hasClients) return;
    for (final position in scroll.positions) {
      if (_keptAside(position)) continue;
      context.reduceMotion
          ? position.jumpTo(0)
          : position.animateTo(0,
              duration: AppMotion.medium, curve: AppMotion.enter);
    }
  }

  /// Whether the list is of a tab of the shelf kept beside the one shown,
  /// which stays where it was
  static bool _keptAside(ScrollPosition position) {
    RenderObject? render =
        position.context.notificationContext?.findRenderObject();
    while (render != null) {
      final data = render.parentData;
      if (data is KeepAliveParentDataMixin && data.keptAlive) return true;
      render = render.parent;
    }
    return false;
  }

  AppBar _buildMultiSelectAppBar(
    BuildContext context,
    List<int> multiSelectList,
  ) {
    return AppBar(
        title: Row(
      children: [
        IconButton(
          tooltip: LocaleKeys.end_selection.tr(),
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            context.read<SelectedBooksCubit>().resetSelection();
          },
        ),
        Text(
          '${LocaleKeys.selected.tr()} ${multiSelectList.length}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    ));
  }

  Widget _buildFAB(
    BuildContext context,
    SetThemeState state,
    List<int> multiSelectList,
  ) {
    if (currentPageIndex == _diaryPage) {
      return ValueListenableBuilder<bool>(
        valueListenable: DiaryScreen.queue,
        builder: (context, queue, _) => FloatingActionButton.extended(
          heroTag: 'diary_record',
          onPressed: () =>
              queue ? showWantSheet(context) : showEntrySheet(context),
          icon: Icon(queue ? Icons.bookmark_add_outlined : Icons.edit_rounded),
          label: Text(queue
              ? LocaleKeys.diary_want_add.tr()
              : LocaleKeys.diary_record.tr()),
        ),
      );
    }
    return currentPageIndex == _statisticsPage ||
            currentPageIndex == _friendsPage
        ? const SizedBox.shrink()
        // the selection is of the books page
        : multiSelectList.isNotEmpty && currentPageIndex == _booksPage
            ? const MultiSelectFAB()
            : FloatingActionButton(
                onPressed: _onFabPressed,
                tooltip: _watchTab(context) == ShelfTab.wanted
                    ? LocaleKeys.add_wanted_book.tr()
                    : LocaleKeys.add_book.tr(),
                // the books waiting in 「あとで登録」, not to be forgotten;
                // not red, it's not an error
                child: ValueListenableBuilder<List<InboxEntry>>(
                  valueListenable: ScanInbox.entries,
                  builder: (context, entries, _) => Semantics(
                    label: entries.isEmpty
                        ? null
                        : LocaleKeys.scan_inbox_count
                            .tr(args: ['${entries.length}']),
                    child: Badge(
                      isLabelVisible: entries.isNotEmpty,
                      backgroundColor: Theme.of(context).colorScheme.tertiary,
                      textColor: Theme.of(context).colorScheme.onTertiary,
                      label: Text('${entries.length}'),
                      child: const Icon(Icons.add_rounded),
                    ),
                  ),
                ),
              );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    AppBar appBar = AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      // the page, the name of the app is on the phone already
      title: Text(_pageTitle),
      actions: [
        // there until it was opened, and says nothing by itself
        ValueListenableBuilder<bool>(
          valueListenable: ReleaseNotes.unseen,
          builder: (context, unseen, _) => unseen
              ? IconButton(
                  onPressed: () => showNewReleaseNotes(context),
                  tooltip: LocaleKeys.release_notes_new.tr(),
                  icon: Badge(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: const Icon(Icons.auto_awesome_outlined),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        currentPageIndex == _booksPage
            ? IconButton(
                onPressed: _goToSearchInUserBooksPage,
                tooltip: LocaleKeys.search_in_books.tr(),
                icon: const Icon(Icons.search_rounded),
              )
            : const SizedBox(),
        // sorting and filters at hand, with a dot when books are hidden
        if (currentPageIndex == _booksPage)
          Builder(builder: (context) {
            final tab = _watchTab(context);
            // they are in the order of their series, and all are there
            if (tab == ShelfTab.wanted) return const SizedBox.shrink();
            final filtered =
                sortBlocOf(context, tab.status, listen: true).state.hasFilters;
            return IconButton(
              onPressed: openSortFilterSheet,
              tooltip: LocaleKeys.sort_filter.tr(),
              icon: Badge(
                isLabelVisible: filtered,
                child: const Icon(Icons.filter_list_rounded),
              ),
            );
          }),
        if (currentPageIndex == _friendsPage) ...[
          IconButton(
            onPressed: () => openFriendQr(context),
            tooltip: LocaleKeys.add_friend_qr.tr(),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
          // a dot when the last automatic exchange had a problem
          BlocBuilder<CardSyncCubit, CardSyncState>(
            buildWhen: (a, b) =>
                (a.lastError != null) != (b.lastError != null) ||
                a.enabled != b.enabled,
            builder: (context, sync) => IconButton(
              onPressed: () => showReadingCardsSheet(context),
              tooltip: sync.enabled && sync.lastError != null
                  ? '${LocaleKeys.reading_cards.tr()}\n'
                      '${LocaleKeys.auto_exchange_failed.tr()}'
                  : LocaleKeys.reading_cards.tr(),
              icon: Badge(
                isLabelVisible: sync.enabled && sync.lastError != null,
                child: const Icon(Icons.contact_mail_outlined),
              ),
            ),
          ),
        ],
        if (currentPageIndex == _booksPage)
          PopupMenuButton<void>(itemBuilder: (_) => _menu())
        else
          // a menu of one would be a press more
          IconButton(
            onPressed: goToSettingsScreen,
            tooltip: LocaleKeys.settings.tr(),
            icon: const Icon(Icons.settings_outlined),
          ),
      ],
    );

    return Platform.isAndroid
        ? appBar
        : PreferredSize(
            preferredSize: Size(double.infinity, appBarHeight),
            child: ClipRRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: appBar,
              ),
            ),
          );
  }
}
