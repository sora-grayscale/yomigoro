import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';

import 'harness.dart';

const _longTitle = 'とても長い題名の小説を本棚に並べたときの表示が崩れないかを確かめるための六十文字くらいの題名です。続きもあります';

Book _book({
  String title = _longTitle,
  String author = '',
  BookStatus status = BookStatus.inProgress,
}) =>
    Book(
      id: 1,
      title: title,
      subtitle: '副題がとても長い場合の表示を確かめるための文字列',
      author: author,
      status: status,
      favourite: true,
      rating: 45,
      pages: 1200,
      currentPage: 480,
      publisher: '株式会社とても長い名前の出版社',
      tags: 'ほしい|||||漫画|||||長いタグの名前',
      readings: [Reading(startDate: DateTime(2026, 12, 1))],
      dateAdded: DateTime(2026, 12, 1),
      dateModified: DateTime(2026, 12, 1),
    );

void main() {
  setUpAll(setUpUi);
  // the display chosen in one test isn't of the next
  setUp(() => HydratedBloc.storage = MemoryStorage());

  final cards = <String, Widget Function(Book)>{
    'list': (book) => BookCardList(
          book: book,
          onPressed: () {},
          heroTag: 'a',
          addBottomPadding: false,
        ),
    'compact list': (book) => BookCardListCompact(
          book: book,
          onPressed: () {},
          heroTag: 'b',
          addBottomPadding: false,
        ),
    // a cell of the grid, not the width of the list
    'grid': (book) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 120,
          height: 180,
          child: BookCardGrid(
            book: book,
            onPressed: () {},
            heroTag: 'c',
            addBottomPadding: false,
          ),
        )),
    'detailed grid': (book) => Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 120,
          height: 240,
          child: BookCardGridDetailed(
            book: book,
            onPressed: () {},
            heroTag: 'd',
            addBottomPadding: false,
          ),
        )),
  };

  for (final card in cards.entries) {
    forEachSize('${card.key} card of a long Japanese title',
        (tester, width, scale) async {
      await pumpAt(
        tester,
        ListView(children: [card.value(_book())]),
        width: width,
        scale: scale,
      );
    });
  }

  forEachSize('a book without a picture has a whole cover in the grid',
      (tester, width, scale) async {
    await pumpAt(
      tester,
      BlocProvider(
        create: (_) => SelectedBooksCubit(),
        child: Builder(builder: (context) {
          context.read<DisplayCubit>().setDisplayType(DisplayType.detailedGrid);
          context.read<DisplayCubit>().setShowTitleOverCover(false);
          return BooksGrid(
            books: [_book(author: '著者')],
            listNumber: 0,
            allBooksCount: 1,
            gridType: DisplayType.detailedGrid,
            gridSize: 3,
            titleOverCover: false,
          );
        }),
      ),
      width: width,
      scale: scale,
    );
    final size = tester.getSize(find.byType(TitleCover));
    expect(size.height / size.width, closeTo(1.5, 0.02));
    // the title is on the cover, the author under it, and each once
    expect(find.text(_book().title), findsNothing);
    expect(find.text('著者'), findsOneWidget);
    expect(tester.widget<TitleCover>(find.byType(TitleCover)).foot,
        isNot(contains('著者')));
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(_book().title))),
        findsOneWidget);
    // two across where titles are large, three else
    expect(size.width, scale > 1.5 ? greaterThan(140) : lessThan(140));
  });

  testWidgets('made covers tell volumes apart and keep clear of marks',
      (tester) async {
    await pumpAt(
      tester,
      BlocProvider(
        create: (_) => SelectedBooksCubit(),
        child: BooksGrid(
          books: [
            _book(title: '銀の匙', author: '荒川 弘').copyWith(subtitle: '巻2'),
            _book(title: '雪国', author: '川端 康成', status: BookStatus.read)
          ],
          listNumber: 0,
          allBooksCount: 2,
          gridType: DisplayType.grid,
          gridSize: 3,
          titleOverCover: true,
        ),
      ),
      width: 360,
      scale: 1.0,
    );
    final covers =
        tester.widgetList<TitleCover>(find.byType(TitleCover)).toList();
    expect(covers.first.foot, '巻2 · 荒川 弘');
    expect(covers.first.top, greaterThan(0));
    expect(covers.last.top, 0);
  });

  testWidgets('a made title keeps clear of a pin and a format under it',
      (tester) async {
    await pumpAt(
      tester,
      BlocProvider(
        create: (_) => SelectedBooksCubit(),
        child: BooksGrid(
          books: [
            _book(title: 'Frankenstein', author: 'Mary Shelley')
                .copyWith(pinned: true, bookFormat: BookFormat.ebook),
          ],
          listNumber: 0,
          allBooksCount: 1,
          gridType: DisplayType.grid,
          gridSize: 3,
          titleOverCover: true,
        ),
      ),
      width: 360,
      scale: 2.0,
    );
    final cover = tester.getTopLeft(find.byType(TitleCover)).dy;
    final top = tester.widget<TitleCover>(find.byType(TitleCover)).top;
    // the title starts a margin of the cover lower still
    final title = cover + top + 13;
    final format = find.byIcon(Icons.tablet_android_rounded);
    expect(tester.getBottomLeft(format).dy, lessThan(title));
    expect(tester.getBottomLeft(find.textContaining('%')).dy, lessThan(title));
  });

  testWidgets('a cover alone says its title and author', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAt(tester, cards['grid']!(_book(author: '著者 名前')),
        width: 360, scale: 1.0);
    expect(find.bySemanticsLabel(RegExp('^とても長い題名.*著者 名前\$')), findsOneWidget);
    handle.dispose();
  });

  for (final theme in themes.entries) {
    testWidgets('list card in the ${theme.key} theme', (tester) async {
      await pumpAt(
        tester,
        ListView(children: [
          for (final status in BookStatus.values)
            cards['list']!(_book(author: '著者 名前', status: status)),
        ]),
        width: 360,
        scale: 1.3,
        theme: theme.value,
      );
    });
  }

  forEachSize('list card with tags shown', (tester, width, scale) async {
    await pumpAt(
      tester,
      Builder(builder: (context) {
        context.read<DisplayCubit>().setShowTagsOnList(true);
        return ListView(children: [
          BookCardList(
            book: _book(author: '著者'),
            onPressed: () {},
            heroTag: 'e',
            addBottomPadding: false,
            selectedTag: '漫画',
          ),
        ]);
      }),
      width: width,
      scale: scale,
    );
    expect(find.byType(ActionChip), findsNWidgets(3));
  });

  for (final theme in themes.entries) {
    testWidgets('list card text is readable in the ${theme.key} theme',
        (tester) async {
      await pumpAt(
        tester,
        ListView(children: [cards['list']!(_book(author: '著者 名前'))]),
        width: 412,
        scale: 1.0,
        theme: theme.value,
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }

  testWidgets('the resolved Japanese theme keeps sizes', (tester) async {
    late ThemeData theme;
    await pumpAt(
      tester,
      Builder(builder: (context) {
        theme = Theme.of(context);
        return const SizedBox();
      }),
      width: 360,
      scale: 1.0,
    );
    final body = theme.textTheme.bodyMedium!;
    expect(body.fontSize, 14);
    expect(body.height, 1.5);
    expect(body.letterSpacing, 0);
    expect(theme.textTheme.labelLarge!.height,
        Typography.dense2021.labelLarge!.height);
    expect(theme.appBarTheme.titleTextStyle!.fontSize, isNotNull);
    expect(
        theme.navigationBarTheme.labelTextStyle!
            .resolve({WidgetState.selected})!.fontSize,
        isNotNull);
  });
}
