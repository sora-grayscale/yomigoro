import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/ja/shelf_classifier.dart';
import 'package:openreads/main.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/book_screen/widgets/category_chip.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    SharedPreferences.setMockInitialValues({});
    bookCubit = _Shelf(const []);
  });

  forEachSize('the order, the authors and how many',
      (tester, width, scale) async {
    final bloc = SortFinishedBooksBloc();
    Widget row(int shown) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: bloc),
            BlocProvider(create: (_) => DisplayCubit()),
          ],
          child: Scaffold(
              body:
                  BrowseRow(status: BookStatus.read, shown: shown, all: 1234)),
        );
    await pumpAt(tester, row(1234), width: width, scale: scale);
    expect(find.text('1234冊'), findsOneWidget);
    Badge dot() => tester.widget<Badge>(find.byType(Badge));
    expect(dot().isLabelVisible, isFalse);

    await tester.tap(find.text('著者別'));
    await tester.pumpAndSettle();
    expect(bloc.state.grouping, BookGrouping.author);
    await tester.tap(find.text('著者別'));
    await tester.pumpAndSettle();
    expect(bloc.state.grouping, BookGrouping.series);

    // filters are told by a dot, and in words
    bloc.add(const ChangeOnlyFavouriteEvent(true));
    await pumpAt(tester, row(12), width: width, scale: scale);
    await tester.pumpAndSettle();
    expect(dot().isLabelVisible, isTrue);
    expect(find.text('12 / 1234冊'), findsOneWidget);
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

    // books are chosen, a series isn't
    await tester.longPress(find.bySemanticsLabel('鋼の錬金術師 3、荒川弘'));
    expect(selected.state, isEmpty);
    await tester.longPress(find.bySemanticsLabel('銀の匙、荒川 弘 著'));
    await tester.pump();
    expect(selected.state, [5]);
    await tester.scrollUntilVisible(find.text('著者なし'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });

  Widget row(Bloc<SortEvent, SortState> bloc, List<BookCategory> categories) =>
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: bloc as SortFinishedBooksBloc),
          BlocProvider(create: (_) => DisplayCubit()),
        ],
        child: Scaffold(
            body: BrowseRow(
                status: BookStatus.read,
                shown: 9,
                all: 9,
                categories: categories)),
      );

  testWidgets('one category is shown, or all again', (tester) async {
    final bloc = SortFinishedBooksBloc();
    await pumpAt(tester, row(bloc, [BookCategory.manga, BookCategory.novel]),
        width: 360, scale: 1);
    await tester.tap(find.text('小説'));
    await tester.pumpAndSettle();
    expect(bloc.state.category, 'novel');
    expect(SortState.fromJson(bloc.state.toJson()!).category, 'novel');
    await tester.tap(find.text('小説'));
    await tester.pumpAndSettle();
    expect(bloc.state.category, null);
    expect(find.text('本棚を分類する'), findsNothing);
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
    await pumpAt(tester, row(SortFinishedBooksBloc(), const []),
        width: width, scale: scale);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('本棚を分類する'));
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

  testWidgets('the offer goes away for good', (tester) async {
    bookCubit = _Shelf([
      for (var i = 1; i < 8; i++)
        _book(i, '本のだい${'あいうえおかき'[i - 1]}', '')..isbn = '9784101010014',
    ]);
    await pumpAt(tester, row(SortFinishedBooksBloc(), const []),
        width: 412, scale: 1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('本棚を分類する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('この案内を表示しない'));
    await tester.pumpAndSettle();
    expect(find.text('本棚を分類する'), findsNothing);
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
