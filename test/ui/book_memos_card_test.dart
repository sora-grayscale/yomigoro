import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/ui/book_screen/widgets/book_memos_card.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  final book = Book(
    id: 5,
    title: 'こころ',
    author: '夏目漱石',
    status: BookStatus.inProgress,
    currentPage: 40,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026),
  );

  forEachSize('the memos fit', (tester, width, scale) async {
    BookMemos.byBook.value = {
      5: [
        BookMemo(
          id: 1,
          bookId: 5,
          page: 12345,
          text: '私はその人を常に先生と呼んでいた。だからここでもただ先生と書くだけで本名は打ち明けない。',
          created: DateTime(2026, 12, 14),
        ),
        BookMemo(
          id: 2,
          bookId: 5,
          text: 'ページのないメモ',
          created: DateTime(2026, 12, 14),
        ),
      ],
    };
    addTearDown(() => BookMemos.byBook.value = const {});
    await pumpAt(
      tester,
      SingleChildScrollView(child: BookMemosCard(book: book)),
      width: width,
      scale: scale,
    );
    expect(find.text('p.12345'), findsOneWidget);
    expect(find.text('ページのないメモ'), findsOneWidget);
  });

  testWidgets('a new memo is at the page being read', (tester) async {
    await pumpAt(
      tester,
      SingleChildScrollView(child: BookMemosCard(book: book)),
      width: 412,
      scale: 1.0,
    );
    expect(find.text('気になった一節や考えたことを、ページと一緒に残せます。'), findsOneWidget);
    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();
    expect(find.text('読書メモを追加'), findsOneWidget);
    expect(find.widgetWithText(TextField, '40'), findsOneWidget);
    // nothing to save yet
    final save =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '保存'));
    expect(save.onPressed, isNull);

    // what's written isn't thrown away by going back
    await tester.enterText(find.byType(TextField).last, '先生');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('変更を破棄しますか？'), findsOneWidget);
    await tester.tap(find.text('編集を続ける'));
    await tester.pumpAndSettle();
    expect(find.text('読書メモを追加'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('破棄'));
    await tester.pumpAndSettle();
    expect(find.text('読書メモを追加'), findsNothing);
  });

  testWidgets('one line on a book not being read, nothing to add in the trash',
      (tester) async {
    final unread = book.copyWith(status: BookStatus.forLater);
    await pumpAt(
      tester,
      SingleChildScrollView(child: BookMemosCard(book: unread)),
      width: 412,
      scale: 1.0,
    );
    expect(find.text('気になった一節や考えたことを、ページと一緒に残せます。'), findsNothing);
    expect(find.text('追加'), findsOneWidget);

    final trashed = book.copyWith(deleted: true);
    await pumpAt(
      tester,
      SingleChildScrollView(child: BookMemosCard(book: trashed)),
      width: 412,
      scale: 1.0,
    );
    expect(find.text('追加'), findsNothing);
  });
}
