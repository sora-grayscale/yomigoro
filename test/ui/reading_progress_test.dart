import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/reading_progress_card.dart';
import 'package:openreads/ui/books_screen/widgets/book_card_list.dart';

import 'harness.dart';

Book _reading() => Book(
      title: '日本の文学',
      author: '作家',
      status: BookStatus.inProgress,
      pages: 1200,
      currentPage: 480,
      readings: [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  setUpAll(setUpUi);
  forEachSize('reading progress fits', (tester, width, scale) async {
    await pumpAt(
        tester,
        ReadingProgressCard(
            book: _reading(), onChanged: (_) {}, onPagesChanged: (_) {}),
        width: width,
        scale: scale);
    expect(find.byIcon(Icons.edit_outlined).hitTestable(), findsOneWidget);
  });

  testWidgets('full-width pages respect the total and submit from the keyboard',
      (tester) async {
    final saved = <int>[];
    await pumpAt(
        tester,
        ReadingProgressCard(
            book: _reading(), onChanged: saved.add, onPagesChanged: (_) {}),
        width: 320,
        scale: 1.3);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '１２０１');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    await tester.enterText(find.byType(TextField), '５２３');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, [523]);
    expect(find.textContaining('523'), findsOneWidget);
  });

  testWidgets('page shortcuts preview changes, reset and respect the last page',
      (tester) async {
    final saved = <int>[];
    await pumpAt(
        tester,
        ReadingProgressCard(
            book: _reading()..currentPage = 1189,
            onChanged: saved.add,
            onPagesChanged: (_) {}),
        width: 320,
        scale: 1.3);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+10'));
    await tester.pumpAndSettle();
    expect(find.textContaining('残り1ページ'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '+10'))
            .onPressed,
        isNull);
    await tester.ensureVisible(find.byIcon(Icons.undo_rounded));
    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('残り11ページ'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.tap(find.text('+1'));
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, [1190]);
  });

  for (final total in [null, 0, 1200]) {
    testWidgets('first shelf entry with total $total and selection mode',
        (tester) async {
      final selection = SelectedBooksCubit();
      addTearDown(selection.close);
      var presses = 0;
      final book = _reading()
        ..currentPage = null
        ..pages = total;
      await pumpAt(
          tester,
          BlocProvider.value(
              value: selection,
              child: ListView(children: [
                BookCardList(
                    book: book,
                    heroTag: 'reading',
                    addBottomPadding: false,
                    onPressed: () => presses++),
              ])),
          width: 320,
          scale: 1.3);
      final edit = find.byIcon(Icons.edit_outlined);
      selection.onBookPressed(42);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(presses, 1);
      expect(find.byType(TextField), findsNothing);
      selection.resetSelection();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '４２');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(presses, 1);
    });
  }
}
