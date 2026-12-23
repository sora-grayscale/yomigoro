import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/ja/new_volumes_checker.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/books_screen.dart';
import 'package:openreads/ui/settings_screen/set_book_lists_order_screen.dart';

import 'harness.dart';

Book _book(int id, String title, BookStatus status, {String? tags}) => Book(
    id: id,
    title: title,
    author: '森見 登美彦',
    status: status,
    tags: tags,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026));

class _Shelf extends Fake implements BookCubit {
  @override
  final List<Book> allBooksNow = [
    _book(1, '読了の本', BookStatus.read),
    _book(2, '積読の本', BookStatus.forLater),
    _book(3, 'ほしい本の題名がとても長いときの本', BookStatus.forLater, tags: wantTag),
    _book(4, '中断の本', BookStatus.unfinished),
  ];
  Book? updated;

  Stream<List<Book>> _of(BookStatus status) => Stream.multi((stream) =>
      stream.add(allBooksNow.where((e) => e.status == status).toList()));

  @override
  Stream<List<Book>> get allBooks =>
      Stream.multi((stream) => stream.add(allBooksNow));
  @override
  Stream<List<Book>> get finishedBooks => _of(BookStatus.read);
  @override
  Stream<List<Book>> get inProgressBooks => _of(BookStatus.inProgress);
  @override
  Stream<List<Book>> get toReadBooks => _of(BookStatus.forLater);
  @override
  Stream<List<Book>> get unfinishedBooks => _of(BookStatus.unfinished);
  @override
  Future<void> updateBook(Book book,
          {Uint8List? cover, BuildContext? context}) async =>
      updated = book;
}

void main() {
  setUpAll(setUpUi);
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    NewVolumesChecker.instance.reset();
  });

  group('the tabs kept from before', () {
    ShelfTabs read(Map<String, dynamic> json) =>
        BookListsOrderCubit().fromJson(json);

    test('ほしい comes after 積読, and 中断 goes', () {
      final tabs = read({
        'book_lists_order': ['read', 'inProgress', 'forLater', 'unfinished']
      });
      expect(tabs.shown, [
        ShelfTab.read,
        ShelfTab.inProgress,
        ShelfTab.forLater,
        ShelfTab.wanted,
      ]);
    });

    test('中断 stays where it was moved to', () {
      final tabs = read({
        'book_lists_order': ['unfinished', 'forLater', 'read', 'inProgress']
      });
      expect(tabs.shown, [
        ShelfTab.unfinished,
        ShelfTab.forLater,
        ShelfTab.wanted,
        ShelfTab.read,
        ShelfTab.inProgress,
      ]);
    });

    test('are the same when written and read again', () {
      final cubit = BookListsOrderCubit()
        ..updateOrder(3, 0)
        ..setShown(ShelfTab.read, false)
        ..setShown(ShelfTab.unfinished, true);
      final again = read(cubit.toJson(cubit.state)!);
      expect(again.order, cubit.state.order);
      expect(again.hidden, {ShelfTab.read});
    });

    test('nothing usable gives them all but 中断', () {
      expect(read({'book_lists_order': 7}).shown, hasLength(4));
      expect(
          read({
            'book_lists_order': [for (final tab in ShelfTab.values) tab.name],
            'hidden_lists': [for (final tab in ShelfTab.values) tab.name],
          }).shown,
          hasLength(1));
    });
  });

  test('the tab of before is opened, by its place in the order of then',
      () async {
    await HydratedBloc.storage.write('BooksTabIndexCubit', {
      'books_tab_index': 1,
    });
    await HydratedBloc.storage.write('BookListsOrderCubit', {
      'book_lists_order': ['read', 'forLater', 'inProgress', 'unfinished'],
    });
    expect(BooksTabIndexCubit().state, ShelfTab.forLater);
    await HydratedBloc.storage.write('BooksTabIndexCubit', {
      'books_tab_index': 2,
    });
    // also once the order was written with ほしい in it
    expect(BooksTabIndexCubit().state, ShelfTab.inProgress);
  });

  test('the last tab is never hidden', () {
    final cubit = BookListsOrderCubit();
    for (final tab in ShelfTab.values) {
      cubit.setShown(tab, false);
    }
    expect(cubit.state.shown, hasLength(1));
  });

  late BookListsOrderCubit order;
  late BooksTabIndexCubit tab;
  late SelectedBooksCubit selected;
  Widget shelf(Widget child) => MultiBlocProvider(providers: [
        BlocProvider(create: (_) => order = BookListsOrderCubit()),
        BlocProvider(create: (_) => tab = BooksTabIndexCubit()),
        BlocProvider(create: (_) => selected = SelectedBooksCubit()),
        BlocProvider(create: (_) => FriendsCubit()),
      ], child: child);

  forEachSize('wanted books are bought from their tab',
      (tester, width, scale) async {
    final shelfBooks = _Shelf();
    bookCubit = shelfBooks;
    await pumpAt(tester, shelf(const BooksScreen()),
        width: width, scale: scale);
    expect(find.text('中断'), findsNothing);
    selected.onBookPressed(1);

    await tester.ensureVisible(find.widgetWithText(Tab, 'ほしい'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'ほしい'));
    await tester.pumpAndSettle();
    expect(tab.state, ShelfTab.wanted);
    expect(selected.state, isEmpty);
    expect(find.text('ほしい本の題名がとても長いときの本'), findsOneWidget);
    expect(find.text('積読の本'), findsNothing);
    await tester.tap(find.text('買った'));
    expect(hasTag(shelfBooks.updated!, wantTag), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('中断 is gone to from the menu, and tabs come and go',
      (tester) async {
    bookCubit = _Shelf();
    await pumpAt(tester, shelf(const BooksScreen()), width: 360, scale: 1);
    tab.setTab(ShelfTab.unfinished);
    order.visit(ShelfTab.unfinished);
    await tester.pumpAndSettle();
    TabBar bar() => tester.widget<TabBar>(find.byType(TabBar));
    expect(bar().controller!.index, 4);
    expect(find.text('中断の本'), findsWidgets);

    // not there the next time, nor is its place taken for another
    expect(BookListsOrderCubit().state.shown,
        isNot(contains(ShelfTab.unfinished)));

    // moved before the one shown, which stays
    tab.setTab(ShelfTab.forLater);
    order.updateOrder(3, 0);
    await tester.pumpAndSettle();
    expect(order.state.shown[bar().controller!.index], ShelfTab.forLater);
    expect(tester.takeException(), isNull);
  });

  forEachSize('tabs are hidden and shown in the settings',
      (tester, width, scale) async {
    await pumpAt(tester, shelf(const SetBookListsOrderScreen()),
        width: width, scale: scale);
    await tester.tap(find.text('中断'));
    await tester.pumpAndSettle();
    expect(order.state.shown, contains(ShelfTab.unfinished));
    await tester.tap(find.text('読了'));
    await tester.pumpAndSettle();
    expect(order.state.shown, isNot(contains(ShelfTab.read)));
    expect(tester.takeException(), isNull);
  });
}
