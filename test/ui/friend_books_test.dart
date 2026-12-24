import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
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
  Widget page(List<CardBook> books, {bool list = false}) {
    done = [];
    return FriendBooks(
      name: _name,
      books: books,
      list: list,
      library: [mine],
      onAdd: done.add,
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
    expect(find.text('2026年'), findsOneWidget);
    final before = find.byType(FriendBookJacket).evaluate().length;
    await tester.tap(find.text('2023年'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendBookJacket).evaluate(),
        hasLength(greaterThanOrEqualTo(before)));
    for (final title in ['日付なし', '積読', '中断']) {
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  forEachSize('the read ones by who wrote them', (tester, width, scale) async {
    CardBook by(String author, String title, int day) => CardBook(
          title: title,
          author: author,
          status: BookStatus.read,
          rating: 45,
          finishDate: DateTime(2026, 5, day),
        );
    final books = [
      by('宮沢 賢治', '銀河鉄道の夜', 9),
      by('荒川弘', '鋼の錬金術師 1', 1),
      by('荒川 弘', '鋼の錬金術師 2', 2),
      by('荒川弘', '銀の匙', 3),
      by('', '広辞苑', 4),
      by('夏目漱石', 'こころ', 5),
    ];
    await pumpAt(tester, page(books), width: width, scale: scale, height: 6000);
    expect(find.text('高評価'), findsOneWidget);
    await tester.tap(find.text('著者別'));
    await tester.pumpAndSettle();
    // the one read most is first, those of nobody last
    double top(String text) => tester
        .getTopLeft(find.textContaining(text, findRichText: true).last)
        .dy;
    expect(top('荒川弘'), lessThan(top('宮沢 賢治')));
    expect(top('夏目漱石'), lessThan(top('著者なし')));

    // the volumes are one cover, which opens them all
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp('^鋼の錬金術師、2冊')).last);
    await tester.pumpAndSettle();
    expect(find.text('鋼の錬金術師 1'), findsOneWidget);
    await tester.tap(find.text('鋼の錬金術師 2'));
    await tester.pumpAndSettle();
    expect(find.text('ほしい本に追加'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  forEachSize('as a list, all that is known is beside the covers',
      (tester, width, scale) async {
    await pumpAt(tester, page(books, list: true),
        width: width, scale: scale, height: 6000);
    expect(find.text(books[7].title), findsOneWidget);
    // the year of the one I have
    await tester.tap(find.text('2024年'));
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
