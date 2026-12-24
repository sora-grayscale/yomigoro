import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/books_screen.dart';
import 'package:openreads/ui/books_screen/widgets/author_shelves.dart';
import 'package:openreads/ui/books_screen/widgets/books_grid.dart';

import 'harness.dart';

Book _book(int id, String title, {bool pinned = false, String? codes}) => Book(
      id: id,
      title: title,
      author: id.isEven ? '夏目漱石' : 'とても長い名前のガブリエル・ガルシア゠マルケス',
      status: BookStatus.forLater,
      tags: wantTag,
      pinned: pinned,
      classification: codes,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

class _Shelf extends Fake implements BookCubit {
  _Shelf(this.books);

  final List<Book> books;

  @override
  List<Book> get allBooksNow => books;
  @override
  Stream<List<Book>> get allBooks => Stream.value(books).asBroadcastStream();
  @override
  Stream<List<Book>> get toReadBooks => Stream.value(books).asBroadcastStream();
  @override
  Stream<List<Book>> get finishedBooks => Stream.value(const []);
  @override
  Stream<List<Book>> get inProgressBooks => Stream.value(const []);
  @override
  Stream<List<Book>> get unfinishedBooks => Stream.value(const []);
}

void main() {
  setUpAll(setUpUi);

  forEachSize('the books to buy are pinned, sorted and put in categories',
      (tester, width, scale) async {
    HydratedBloc.storage = MemoryStorage();
    bookCubit = _Shelf([
      _book(1, 'C', pinned: true),
      _book(2, 'A', codes: 'ndc:913.6'),
      _book(3, 'B', pinned: true, codes: 'ndc:913.6'),
    ]);
    final display = DisplayCubit();
    await pumpAt(
      tester,
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => BookListsOrderCubit()),
          BlocProvider(
              create: (_) => BooksTabIndexCubit()..setTab(ShelfTab.wanted)),
          BlocProvider(create: (_) => SelectedBooksCubit()),
          BlocProvider(create: (_) => FriendsCubit()),
          BlocProvider.value(value: display),
        ],
        child: const BooksScreen(),
      ),
      width: width,
      scale: scale,
      height: 1600,
    );
    await tester.pumpAndSettle();
    final tops = [
      for (final title in ['B', 'C', 'A'])
        tester.getTopLeft(find.text(title).last).dy
    ];
    expect(tops, [...tops]..sort());
    expect(find.byIcon(Icons.push_pin), findsNWidgets(2));
    expect(find.text('買った'), findsNWidgets(3));

    display.setCategory('novel');
    await tester.pumpAndSettle();
    expect(find.text('買った'), findsNWidgets(2));

    display.setGrid(true);
    await tester.pumpAndSettle();
    expect(find.byType(BooksGrid), findsOneWidget);
    display.setGrouping(BookGrouping.author);
    await tester.pumpAndSettle();
    expect(find.byType(AuthorShelves), findsOneWidget);
    // one that no book is of leads back
    display.setCategory('children');
    await tester.pumpAndSettle();
    await tester.tap(find.text('フィルタを解除'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthorShelves), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
