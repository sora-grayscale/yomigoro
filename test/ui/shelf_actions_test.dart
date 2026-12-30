import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/widgets.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';
import 'package:rxdart/rxdart.dart';

import 'harness.dart';

Book _book(int id, String title, {String? tags, String? publisher}) => Book(
    id: id,
    title: title,
    author: '著者',
    tags: tags,
    publisher: publisher,
    status: BookStatus.read,
    readings: const [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026));

class _Shelf extends Fake implements BookCubit {
  final books = BehaviorSubject<List<Book>>();
  @override
  Stream<List<Book>> get allBooks => books.stream;
}

void main() {
  setUpAll(setUpUi);

  testWidgets('the books of a tag stay of it, as they are now', (tester) async {
    final shelf = _Shelf();
    addTearDown(shelf.books.close);
    bookCubit = shelf;
    shelf.books.add([
      _book(1, 'SFの本', tags: 'SF', publisher: '早川書房'),
      _book(2, '歴史の本', tags: '歴史', publisher: '岩波書店'),
    ]);
    final selected = SelectedBooksCubit();
    addTearDown(selected.close);
    await pumpAt(
        tester,
        BlocProvider.value(
          value: selected,
          child: const Column(children: [
            Expanded(child: SimiliarBooksScreen(tag: 'SF')),
            Expanded(child: SimiliarBooksScreen(publisher: '岩波書店')),
          ]),
        ),
        width: 412,
        scale: 1);
    await tester.pumpAndSettle();
    List<Iterable<int?>> lists() => tester
        .widgetList<BooksList>(find.byType(BooksList))
        .map((e) => e.books.map((e) => e.id))
        .toList();
    expect(lists(), [
      [1],
      [2]
    ]);
    // there is no bar for books chosen here
    await tester.longPress(find.text('SFの本'));
    expect(selected.state, isEmpty);

    shelf.books.add([_book(2, '歴史の本', tags: 'SF', publisher: '岩波書店')]);
    await tester.pumpAndSettle();
    expect(lists(), [
      [2],
      [2]
    ]);
  });

  for (final grid in [false, true]) {
    testWidgets('a series is chosen with its volumes, grid: $grid',
        (tester) async {
      final volumes = [for (var i = 1; i < 4; i++) _book(i, '巻$i')];
      final groups = {3: SeriesGroup('series', volumes)};
      final books = [volumes.last, _book(9, '別の本')];
      final selected = SelectedBooksCubit();
      addTearDown(selected.close);
      await pumpAt(
          tester,
          BlocProvider.value(
            value: selected,
            child: grid
                ? BooksGrid(
                    books: books,
                    listNumber: 1,
                    gridType: DisplayType.grid,
                    gridSize: 2,
                    titleOverCover: true,
                    seriesGroups: groups)
                : BooksList(books: books, listNumber: 1, seriesGroups: groups),
          ),
          width: 412,
          scale: 1);
      final series = grid ? find.byType(BookCardGrid).first : find.text('巻3');
      final at = tester.getCenter(series);
      await tester.longPressAt(at);
      await tester.pumpAndSettle();
      expect(selected.state, unorderedEquals([1, 2, 3]));
      // one volume let go of elsewhere: the rest is chosen again
      selected.onBookPressed(1);
      await tester.pumpAndSettle();
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(selected.state, unorderedEquals([1, 2, 3]));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(selected.state, isEmpty);
    });
  }

  forEachSize('the status, its button and the heart fit',
      (tester, width, scale) async {
    var liked = 0, changed = 0;
    await pumpAt(
        tester,
        Padding(
          padding: const EdgeInsets.all(25),
          child: SingleChildScrollView(
            child: BookStatusDetail(
              book: _book(1, '本'),
              statusIcon: Icons.autorenew,
              statusText: '読書中',
              onLikeTap: () => liked++,
              showChangeStatus: true,
              changeStatusText: 'もう一度読む',
              changeStatusAction: () => changed++,
              showRatingAndLike: true,
            ),
          ),
        ),
        width: width,
        scale: scale);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(48));
    await tester.tap(find.text('もう一度読む'));
    final heart = find.byTooltip('お気に入り');
    await tester.ensureVisible(heart);
    // all of what is pressed, more than what is painted
    expect(
        tester
            .getSize(
                find.ancestor(of: heart, matching: find.byType(IconButton)))
            .height,
        greaterThanOrEqualTo(48));
    await tester.tap(heart);
    expect([changed, liked], [1, 1]);
  });
}
