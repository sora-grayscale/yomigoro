import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_books.dart';

import 'harness.dart';

const _name = '二十文字くらいのとても長い名前の友達さん';

CardBook _book(int i, BookStatus status, {DateTime? date, int? rating}) =>
    CardBook(
      title: 'とても長い題名の小説を友達が読んでいるとき $i',
      author: '著者の名前がとても長い場合 $i',
      status: status,
      rating: rating,
      pages: 320,
      currentPage: status == BookStatus.inProgress ? 96 : null,
      finishDate: date,
    );

void main() {
  setUpAll(setUpUi);

  final books = [
    for (var i = 0; i < 5; i++) _book(i, BookStatus.inProgress),
    for (var i = 10; i < 22; i++)
      _book(i, BookStatus.read, date: DateTime(2026 - i % 4, 5), rating: 45),
    _book(30, BookStatus.read),
    _book(40, BookStatus.forLater),
    _book(50, BookStatus.unfinished),
  ];
  final mine = Book(
    id: 7,
    title: books[5].title,
    author: books[5].author,
    status: BookStatus.read,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026),
  );

  List<Object> done = [];
  Widget page(List<CardBook> books, {int picks = 4, bool list = false}) {
    done = [];
    return FriendBooks(
      name: _name,
      books: books,
      list: list,
      library: [mine],
      recommendations: [
        for (final book
            in books.where((e) => e.rating != null).skip(1).take(picks))
          Recommendation(keys: {book.title}, book: book, from: [_name])
            ..rating = 45,
      ],
      onAdd: done.add,
      onHide: done.add,
      onOpenMine: done.add,
    );
  }

  forEachSize('all of a card can be read', (tester, width, scale) async {
    await pumpAt(tester, page(books), width: width, scale: scale, height: 6000);
    expect(find.text('96 / 320'), findsNWidgets(3));
    await tester.tap(find.text('ほか2冊'));
    await tester.pumpAndSettle();
    expect(find.text('96 / 320'), findsNWidgets(5));

    // the newest two years are open, the others by a press
    expect(find.text('読了 2026年'), findsOneWidget);
    final before = find.byType(FriendBookJacket).evaluate().length;
    await tester.tap(find.text('読了 2023年'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendBookJacket).evaluate(),
        hasLength(greaterThanOrEqualTo(before)));
    for (final title in ['読了 日付なし', '積読', '中断']) {
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  forEachSize('as a list, all that is known is beside the covers',
      (tester, width, scale) async {
    await pumpAt(tester, page(books, picks: 0, list: true),
        width: width, scale: scale, height: 6000);
    expect(find.text(books[7].title), findsOneWidget);
    // the year of the one I have
    await tester.tap(find.text('読了 2024年'));
    await tester.pumpAndSettle();
    expect(find.textContaining('★4.5 · ', findRichText: true), findsWidgets);
    expect(find.textContaining('持っている本', findRichText: true), findsOneWidget);
    await tester.tap(find.text(books[7].title));
    await tester.pumpAndSettle();
    expect(find.text('ほしい本に追加'), findsOneWidget);
  });

  forEachSize('a book is wanted from what a press opens',
      (tester, width, scale) async {
    await pumpAt(tester, page(books), width: width, scale: scale);
    await tester.tap(find.byType(FriendBookJacket).first);
    await tester.pumpAndSettle();
    // not a recommendation
    expect(find.text('興味なし'), findsNothing);
    await tester.ensureVisible(find.text('ほしい本に追加'));
    await tester.tap(find.text('ほしい本に追加'));
    await tester.pumpAndSettle();
    expect(done.single, isA<CardBook>());
  });

  testWidgets('a book I have is opened, not wanted', (tester) async {
    await pumpAt(tester, page([books[5]]), width: 360, scale: 1);
    final semantics = tester.ensureSemantics();
    final cover = find.bySemanticsLabel(RegExp('持っている本'));
    expect(cover, findsOneWidget);
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text('ほしい本に追加'), findsNothing);
    await tester.tap(find.text('自分の本を開く'));
    await tester.pumpAndSettle();
    expect(done.single, mine);
    semantics.dispose();
  });

  testWidgets('an empty card says so', (tester) async {
    await pumpAt(tester, page([]), width: 320, scale: 2);
    expect(find.textContaining('本が入っていません'), findsOneWidget);
  });

  for (final theme in themes.entries) {
    testWidgets('readable in the ${theme.key} theme', (tester) async {
      await pumpAt(tester, page(books),
          width: 360, scale: 1, theme: theme.value);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  }
}
