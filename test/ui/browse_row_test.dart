import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_wanted_books_bloc.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/home_screen/widgets/sort_bottom_sheet.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/ja/shelf_classifier.dart';
import 'package:openreads/main.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/book_screen/widgets/category_chip.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_event.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/author_shelves.dart';
import 'package:openreads/ui/books_screen/widgets/browse_row.dart';

import 'harness.dart';

Book _book(int id, String title, String author) => Book(
      id: id,
      title: title,
      author: author,
      status: BookStatus.read,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

class _Shelf extends Fake implements BookCubit {
  _Shelf(this.allBooksNow);

  @override
  final List<Book> allBooksNow;

  @override
  Stream<List<int>> get finishedYears => Stream.value([2026, 2025]);

  @override
  Stream<List<String>> get tags => Stream.value(['小説', '漫画']);

  /// The books put in a category, and where
  final changed = <List<Book>, BookCategory?>{};

  @override
  Future<List<Book>> setCategory(
      List<Book> books, BookCategory? category) async {
    changed[books] = category;
    return [for (final book in books) withCategory(book, category)];
  }
}

void main() {
  setUpAll(setUpUi);
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    bookCubit = _Shelf(const []);
  });

  late DisplayCubit display;
  setUp(() => display = DisplayCubit());

  Widget row(List<Book> books, {int? shown, ShelfTab tab = ShelfTab.read}) =>
      BlocProvider.value(
        value: display,
        child: Scaffold(
            body: BrowseRow(
                tab: tab, shown: shown ?? books.length, books: books)),
      );

  final mixed = [
    _book(1, '鋼の錬金術師 1', '荒川弘')..tags = '漫画',
    _book(2, 'こころ', '夏目漱石')..classification = 'ndc:913.6',
    _book(3, '坊っちゃん', '夏目漱石')..classification = 'ndc:913.6',
  ];

  forEachSize('what is shown, how many, and one category for all tabs',
      (tester, width, scale) async {
    await pumpAt(tester, row(mixed), width: width, scale: scale);
    expect(find.textContaining('すべて  3冊', findRichText: true), findsOneWidget);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);

    await tester.tap(find.byTooltip('分類で絞る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('小説'));
    await tester.pumpAndSettle();
    expect(display.state.category, 'novel');
    expect(DisplayState.fromJson(display.state.toJson())!.category, 'novel');

    // the same in another tab, though it has none of it
    await pumpAt(
        tester, row([_book(9, '城', '')], shown: 0, tab: ShelfTab.wanted),
        width: width, scale: scale);
    expect(find.textContaining('小説  0冊', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('分類で絞る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('すべて'));
    await tester.pumpAndSettle();
    expect(display.state.category, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters are told by a dot, and in words', (tester) async {
    await pumpAt(tester, row(mixed, shown: 1), width: 360, scale: 1);
    tester
        .element(find.byType(BrowseRow))
        .read<SortFinishedBooksBloc>()
        .add(const ChangeOnlyFavouriteEvent(true));
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    expect(find.textContaining('1 / 3冊', findRichText: true), findsOneWidget);
  });

  test('covers and a list come back the way they were', () {
    display.setDisplayType(DisplayType.compactList);
    display.setGrid(true);
    expect(display.state.type, DisplayType.grid);
    display.setDisplayType(DisplayType.detailedGrid);
    display.setGrid(false);
    expect(display.state.type, DisplayType.compactList);
    display.setGrid(true);
    expect(display.state.type, DisplayType.detailedGrid);
  });

  test('ほしい has an order of its own', () async {
    final later = SortForLaterBooksBloc();
    final wanted = SortWantedBooksBloc();
    expect(wanted.state.sortType, SortType.byTitle);
    wanted.add(const ChangeSortTypeEvent(SortType.byPages));
    await wanted.stream.first;
    expect(later.state.sortType, SortType.byDateAdded);
    expect(SortWantedBooksBloc().state.sortType, SortType.byPages);
    expect(SortForLaterBooksBloc().state.sortType, SortType.byDateAdded);
  });

  forEachSize('one sheet for all shelves, and the order in words',
      (tester, width, scale) async {
    tester.view.physicalSize = Size(width, 800);
    late BuildContext context;
    await pumpAt(
      tester,
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => BookListsOrderCubit()),
          BlocProvider(create: (_) => BooksTabIndexCubit()),
          BlocProvider.value(value: display),
        ],
        child: Builder(builder: (inner) {
          context = inner;
          return const SortBottomSheet();
        }),
      ),
      width: width,
      scale: scale,
    );
    final sort = context.read<SortFinishedBooksBloc>();
    Future<void> press(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await press('表紙');
    expect(display.state.isGrid, isTrue);
    await press('著者');
    expect(display.state.grouping, BookGrouping.author);
    Future<void> by(String text) async {
      await tester.ensureVisible(find.byTooltip('並び替え'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('並び替え'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await by('著者');
    expect(sort.state.sortType, SortType.byAuthor);
    await press('ん→あ');
    expect(sort.state.isAsc, isFalse);
    await by('ページ');
    expect(find.text('多い順'), findsOneWidget);

    expect(find.text('お気に入りのみ'), findsNothing);
    await press('絞り込み');
    await press('お気に入りのみ');
    await press('2025');
    await press('小説');
    expect(sort.state.onlyFavourite, isTrue);
    expect(sort.state.years, '2025');
    expect(sort.state.tags, '小説');
    await press('2025');
    expect(sort.state.years, isNull);
    await press('フィルタを解除');
    expect(sort.state.hasFilters, isFalse);
    expect(tester.takeException(), isNull);
  });

  forEachSize('a shelf for each author', (tester, width, scale) async {
    final volumes = [
      for (var i = 1; i < 4; i++) _book(i, '鋼の錬金術師 $i', '荒川弘'),
    ];
    final groups = <int, SeriesGroup>{};
    final hagane = groupSeries(volumes, groups);
    final gin = _book(5, '銀の匙', '荒川 弘 著');
    final selected = SelectedBooksCubit();
    await pumpAt(
      tester,
      BlocProvider.value(
        value: selected,
        child: Scaffold(
          body: AuthorShelves(
            shelves: [
              AuthorShelf('荒川弘', [...hagane, gin]),
              AuthorShelf('とても長い名前のガブリエル・ガルシア゠マルケス', [_book(6, '百年の孤独', '')]),
              AuthorShelf('', [_book(7, '広辞苑', '')]),
            ],
            seriesGroups: groups,
            status: BookStatus.read,
          ),
        ),
      ),
      width: width,
      scale: scale,
    );
    // the volumes are counted, and shown as one
    expect(find.text('荒川弘'), findsOneWidget);
    expect(find.text('4冊'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // a series is chosen with all of its volumes, and let go of so
    await tester.longPress(find.bySemanticsLabel('鋼の錬金術師 3、荒川弘'));
    await tester.pump();
    expect(selected.state, unorderedEquals([1, 2, 3]));
    await tester.tap(find.bySemanticsLabel('鋼の錬金術師 3、荒川弘'));
    await tester.pump();
    expect(selected.state, isEmpty);
    await tester.longPress(find.bySemanticsLabel('銀の匙、荒川 弘 著'));
    await tester.pump();
    expect(selected.state, [5]);
    await tester.scrollUntilVisible(find.text('著者なし'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });

  forEachSize('the shelf is classified after telling what is sent',
      (tester, width, scale) async {
    final answer = Completer<BookLookupResult>();
    ShelfClassifier.shelf = ShelfClassifier(
      now: (id) async => bookCubit.allBooksNow![id - 1],
      byTitle: (_) async => const [],
      byISBN: (isbn) => answer.future,
      save: (_, {required last}) async {},
    );
    bookCubit = _Shelf([
      for (var i = 1; i < 8; i++)
        _book(i, '本のだい${'あいうえおかき'[i - 1]}', '')..isbn = '9784101010014',
    ]);
    await pumpAt(tester, row(bookCubit.allBooksNow!),
        width: width, scale: scale);
    await tester.tap(find.byTooltip('分類で絞る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本棚を分類する'));
    await tester.pumpAndSettle();
    expect(find.textContaining('7冊の題名とISBN'), findsOneWidget);
    await tester.ensureVisible(find.text('分類をはじめる'));
    await tester.tap(find.text('分類をはじめる'));
    await tester.pump();
    expect(find.text('分類中 0 / 7'), findsWidgets);
    answer.complete(const BookLookupResult.failed());
    await tester.pumpAndSettle();
    expect(find.textContaining('0冊まで分類しました'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  forEachSize('a category is changed for the whole series, or one book',
      (tester, width, scale) async {
    final books = [
      for (var i = 1; i < 4; i++)
        _book(i, '薬屋のひとりごと $i', '日向夏')..classification = 'ndc:913.6',
    ];
    final shelf = _Shelf(books);
    bookCubit = shelf;
    final current = CurrentBookCubit()..setBook(books.first);
    await pumpAt(
      tester,
      BlocProvider.value(
        value: current,
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: BlocBuilder<CurrentBookCubit, Book>(
                builder: (_, book) => CategoryChip(book: book)),
          ),
        ),
      ),
      width: width,
      scale: scale,
    );
    await tester.tap(find.text('小説'));
    await tester.pumpAndSettle();
    expect(find.text('シリーズの3冊すべて'), findsOneWidget);
    await tester.ensureVisible(find.text('漫画'));
    await tester.tap(find.text('漫画'));
    await tester.pumpAndSettle();
    expect(shelf.changed.keys.single.length, 3);
    expect(shelf.changed.values.single, BookCategory.manga);
    // and it's seen at once
    expect(find.text('漫画'), findsOneWidget);

    // back to where the codes put it, this one only
    await tester.tap(find.text('漫画'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('自動に戻す'));
    await tester.tap(find.text('自動に戻す'));
    await tester.pumpAndSettle();
    expect(shelf.changed.keys.last.length, 1);
    expect(find.text('小説'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
