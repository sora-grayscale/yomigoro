import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/display_screen/display_screen.dart';

import 'harness.dart';

Book _book(int id, {String? tag}) => Book(
    id: id,
    title: '図書館のある街の物語 第$id巻',
    subtitle: '長い長い副題のついた本',
    author: '著者の名前',
    tags: tag,
    status: BookStatus.inProgress,
    pages: 250,
    currentPage: 130,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026));

void main() {
  setUpAll(setUpUi);
  testWidgets(
      'preview excludes private, wanted and deleted books and ignores taps',
      (tester) async {
    await pumpAt(
        tester,
        DisplayScreen(library: [
          _book(1, tag: privateTag),
          _book(2, tag: wantTag),
          _book(3)..deleted = true,
          _book(4)
        ]),
        width: 390,
        scale: 1);
    final books = tester.widget<BooksList>(find.byType(BooksList)).books;
    expect(books.single.id, 4);
    await tester.tapAt(tester.getCenter(find.byType(BookCardList)));
    await tester.pumpAndSettle();
    expect(find.byType(DisplayScreen), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });
  testWidgets('empty shelf has a sample and switching to compact changes cards',
      (tester) async {
    await pumpAt(tester, const DisplayScreen(), width: 390, scale: 1);
    expect(find.byType(BookCardList), findsWidgets);
    await tester.tap(find.byIcon(Icons.view_list_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(BookCardListCompact), findsWidgets);
  });
  for (final type in [DisplayType.grid, DisplayType.detailedGrid]) {
    testWidgets('narrow grid with large type in $type', (tester) async {
      await pumpAt(tester,
          DisplayScreen(library: [for (int i = 1; i <= 4; i++) _book(i)]),
          width: 320, scale: 2);
      final display =
          tester.element(find.byType(DisplayScreen)).read<DisplayCubit>();
      display.setGridSize(4);
      display.setDisplayType(type);
      await tester.pumpAndSettle();
      expect(tester.widget<BooksGrid>(find.byType(BooksGrid)).gridSize, 4);
      display.setShowTitleOverCover(false);
      await tester.pumpAndSettle();
      expect(tester.widget<BooksGrid>(find.byType(BooksGrid)).titleOverCover,
          isFalse);
    });
  }
}
