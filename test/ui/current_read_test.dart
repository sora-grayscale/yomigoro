import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/current_read.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/resources/repository.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/books_screen/widgets/books_grid.dart';
import 'package:openreads/ui/books_screen/widgets/books_list.dart';
import 'package:openreads/ui/books_screen/widgets/current_read.dart';
import 'package:openreads/ui/display_screen/display_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

Book _book(int id) => Book(
    id: id,
    title: '夜は短し歩けよ乙女',
    author: '森見 登美彦',
    status: BookStatus.inProgress,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026),
    pages: 320,
    currentPage: 168);

ReadingLogEntry _entry(int id, int day) => ReadingLogEntry(
    bookId: id, day: DateTime(2026, 1, day), fromPage: 1, toPage: 20);

class _Repo extends Fake implements Repository {
  Book saved = _book(1);
  int lists = 0;
  int singles = 0;
  @override
  Future<List<Book>> getBooks(int status) async {
    lists++;
    return status == saved.status.index ? [saved] : [];
  }

  @override
  Future<List<Book>> getAllNotDeletedBooks() async {
    lists++;
    return [saved];
  }

  @override
  Future<Book?> getBook(int index) async {
    singles++;
    return saved;
  }
}

class _Shelf extends Fake implements BookCubit {
  @override
  final inProgressBooks = Stream.value([_book(1)]).asBroadcastStream();
}

void main() {
  setUpAll(setUpUi);
  test('daily activity wins over pin, ties use last page saved', () {
    final books = [
      _book(1)..pinned = true,
      _book(2),
      _book(3)..deleted = true,
      _book(4)..status = BookStatus.read
    ];
    final log = [
      _entry(2, 4),
      _entry(2, 1),
      _entry(1, 2),
      _entry(3, 10),
      _entry(4, 11)
    ];
    expect(currentRead(books.skip(2), log), isNull);
    expect(currentRead(books, log), books[1]);
    log.add(_entry(1, 4));
    expect(currentRead(books.reversed, log), books.first);
    expect(currentRead(books, log, lastPageBookId: 2), books[1]);
  });
  test('old display preferences enable the shortcut', () {
    expect(DisplayState.fromJson({'display_state': 'grid'})!.showCurrentRead,
        isTrue);
    expect(
        DisplayState.fromJson(
                {'display_state': 'grid', 'show_current_read': false})!
            .showCurrentRead,
        isFalse);
  });
  test('page refresh updates search and both streams with a single row read',
      () async {
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final repo = _Repo();
    final cubit = BookCubit(repository: repo);
    addTearDown(cubit.close);
    final before = await cubit.allBooks.first;
    await cubit.inProgressBooks.first;
    await cubit.getSearchBooks('乙女');
    final reads = repo.lists;
    repo.saved = repo.saved.copyWith(currentPage: 200);
    await cubit.refreshReadingPage(1);
    expect(repo.lists, reads);
    expect(repo.singles, 1);
    expect(before.single.currentPage, 168);
    expect(cubit.allBooksNow!.single.currentPage, 200);
    expect((await cubit.inProgressBooks.first).single.currentPage, 200);
    expect((await cubit.searchBooks.first).single.book.currentPage, 200);
    repo.saved = repo.saved.copyWith()..status = BookStatus.read;
    await cubit.refreshReadingPage(1);
    expect((await cubit.inProgressBooks.first), isEmpty);
    expect((await cubit.finishedBooks.first).single, repo.saved);
  });
  forEachSize('recent book with page progress', (tester, width, scale) async {
    int? saved;
    var opened = false;
    await pumpAt(
        tester,
        CurrentReadCard(
            book: _book(1),
            streak: ReadingStreak(
                [for (var i = 1; i < 13; i++) DateTime(2026, 1, i)],
                DateTime(2026, 1, 13)),
            onOpen: () => opened = true,
            onSave: (p) async {
              saved = p;
            }),
        width: width,
        scale: scale);
    expect(find.textContaining('53%'), findsOneWidget);
    expect(find.text('12日つづいています'), findsOneWidget);
    await tester.tap(find.text('夜は短し歩けよ乙女'));
    expect(opened, isTrue);
    await tester.tap(find.text('記録する'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '３２１');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, isNull);
    await tester.enterText(find.byType(TextField), '２００');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, 200);
  });
  testWidgets('hide during selection', (tester) async {
    bookCubit = _Shelf();
    await pumpAt(
        tester,
        BlocProvider(
            create: (_) => SelectedBooksCubit(), child: const CurrentRead()),
        width: 360,
        scale: 1);
    await tester.pumpAndSettle();
    expect(find.byType(CurrentReadCard), findsOneWidget);
    tester
        .element(find.byType(CurrentRead))
        .read<SelectedBooksCubit>()
        .onBookPressed(1);
    await tester.pumpAndSettle();
    expect(find.byType(CurrentReadCard), findsNothing);
  });
  testWidgets('grid shows progress at narrow widths', (tester) async {
    await pumpAt(
        tester,
        BlocProvider(
            create: (_) => SelectedBooksCubit(),
            child: BooksGrid(
                books: [_book(1)..pinned = true],
                listNumber: 1,
                allBooksCount: 1,
                gridType: DisplayType.grid,
                gridSize: 4,
                titleOverCover: true)),
        width: 320,
        scale: 2);
    expect(find.textContaining('53%'), findsOneWidget);
  });
  testWidgets('covers are not built again while scrolling', (tester) async {
    await pumpAt(
        tester,
        BlocProvider(
            create: (_) => SelectedBooksCubit(),
            child: BooksGrid(
                books: [for (var i = 1; i < 60; i++) _book(i)],
                listNumber: 1,
                allBooksCount: 59,
                gridType: DisplayType.grid,
                gridSize: 3,
                titleOverCover: true)),
        width: 360,
        scale: 1);
    final before = tester.widget(find.byType(BookCover).at(4));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -30));
    await tester.pump();
    expect(tester.widget(find.byType(BookCover).at(4)), same(before));
  });
  testWidgets('compact progress is shown for volumes only', (tester) async {
    final first = _book(1);
    final second = _book(2);
    await pumpAt(
        tester,
        BlocProvider(
            create: (_) => SelectedBooksCubit(),
            child: BooksList(
                books: [first, second],
                listNumber: 1,
                allBooksCount: 2,
                seriesGroups: {
                  1: SeriesGroup('series', [first, _book(3)])
                })),
        width: 320,
        scale: 2);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    tester
        .element(find.byType(BooksList))
        .read<DisplayCubit>()
        .setDisplayType(DisplayType.compactList);
    await tester.pumpAndSettle();
    expect(find.textContaining('53%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
  testWidgets('display settings wrap', (tester) async {
    await pumpAt(tester, const DisplayScreen(), width: 320, scale: 2);
    final display =
        tester.element(find.byType(DisplayScreen)).read<DisplayCubit>();
    final option = find.text('本棚の上に読書中の本を表示');
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(display.state.showCurrentRead, isFalse);
    display.setDisplayType(DisplayType.grid);
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
  });
}
