import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_books.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';
import 'package:openreads/ui/friends_screen/friends_view.dart';

import 'harness.dart';

const _longName = '二十文字くらいのとても長い名前の友達さん';
const _longTitle = 'とても長い題名の小説を友達が読み終えたときに表示が崩れないかを確かめる題名';

final _now = DateTime(2026, 12, 10);

CardBook _book(int i, {bool liked = false}) => CardBook(
      title: '$_longTitle $i',
      author: '著者の名前がとても長い場合 $i',
      isbn: '978406000000$i',
      status: BookStatus.read,
      rating: liked ? 45 : null,
      favourite: liked,
      finishDate: _now,
    );

Friend _friend(int i, {String? pubkey}) => Friend(
      friendId: 'f$i',
      cardId: 'c$i',
      name: i.isEven ? _longName : '友$i',
      updatedAt: _now,
      bookCount: 120,
      pubkey: pubkey,
    );

ReadingCard _card(int i) => ReadingCard(
      fromId: 'c$i',
      fromName: _friend(i).name,
      updatedAt: _now,
      books: [for (var b = 0; b < 3; b++) _book(b, liked: true)],
    );

Widget _view({
  int friends = 3,
  int events = 30,
  int recommendations = 5,
  int together = 0,
  int works = 0,
  Set<String> news = const {},
  bool cards = true,
  String? nudge = '前回カードを送ってから3冊読み終えました',
}) {
  final list = [for (var i = 0; i < friends; i++) _friend(i, pubkey: 'k$i')];
  return FriendsView(
    news: news,
    friends: list,
    cards: {
      if (cards)
        for (var i = 0; i < friends; i++) 'f$i': _card(i)
    },
    together: [
      for (var i = 0; i < together; i++)
        WantedTogether(
            {'id': '$i', 'title': _longTitle, 'kind': 'movie', 'year': 2021},
            const [_longName, '友1']),
    ],
    events: [
      for (var i = 0; i < works; i++)
        FriendEvent(
          friendId: 'f0',
          name: _longName,
          work: SharedWork(
              title: '$_longTitle $i',
              kind: 'movie',
              year: 2021,
              viewed: true,
              rating: 45),
          kind: FriendEventKind.watched,
          date: _now,
        ),
      for (var i = 0; i < events; i++)
        FriendEvent(
          friendId: 'f0',
          name: _longName,
          book: _book(i),
          kind: i.isEven ? FriendEventKind.finished : FriendEventKind.started,
          date: _now,
        ),
    ],
    recommendations: [
      for (var i = 0; i < recommendations; i++)
        Recommendation(
          keys: {'k$i'},
          book: _book(i, liked: true),
          from: [_longName, '友1', '友3'],
        )..rating = 45,
    ],
    covers: LibraryCovers.empty,
    waitingForKey: const {'f1'},
    nudge: nudge,
    onSendCard: () {},
    onImport: () {},
    onAddFriend: () {},
    onOpenFriend: (_) {},
    onFriendOptions: (_) {},
    onAddToWanted: (_) {},
    onHide: (_) {},
  );
}

void main() {
  setUpAll(setUpUi);

  forEachSize('no friends yet', (tester, width, scale) async {
    await pumpAt(tester, _view(friends: 0, events: 0, recommendations: 0),
        width: width, scale: scale);
    expect(find.byType(FilledButton), findsWidgets);
  });

  forEachSize('a friend added with QR whose card is to come',
      (tester, width, scale) async {
    await pumpAt(
      tester,
      _view(friends: 1, events: 0, recommendations: 0, cards: false),
      width: width,
      scale: scale,
    );
  });

  forEachSize('12 friends with long names, 30 events and picks',
      (tester, width, scale) async {
    await pumpAt(tester, _view(friends: 12), width: width, scale: scale);
  });

  forEachSize('something new is marked and there without 「もっと見る」',
      (tester, width, scale) async {
    final event = FriendEvent(
        friendId: 'f0',
        name: _longName,
        book: _book(11),
        kind: FriendEventKind.started,
        date: _now);
    await pumpAt(tester, _view(news: {event.key}),
        width: width, scale: scale, height: 6000);
    expect(find.textContaining('新着', findRichText: true), findsOneWidget);
    expect(find.textContaining('$_longTitle 11'), findsWidgets);
  });

  forEachSize('books and works can be seen apart',
      (tester, width, scale) async {
    await pumpAt(tester, _view(works: 2, events: 2, recommendations: 0),
        width: width, scale: scale, height: 2400);
    expect(find.byType(FriendPoster), findsNWidgets(2));
    expect(find.byType(FriendBookJacket), findsNWidgets(2));
    await tester.tap(find.widgetWithText(ChoiceChip, '本'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendPoster), findsNothing);
    expect(find.byType(FriendBookJacket), findsNWidgets(2));
    await tester.tap(find.widgetWithText(ChoiceChip, '映画・ドラマ・アニメ'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendPoster), findsNWidgets(2));
    expect(find.byType(FriendBookJacket), findsNothing);
  });

  testWidgets('news of the kind not looked at are shown as they come',
      (tester) async {
    await pumpAt(tester, _view(works: 1, events: 2, recommendations: 0),
        width: 360, scale: 1, height: 2400);
    await tester.tap(find.widgetWithText(ChoiceChip, '本'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendPoster), findsNothing);
    final event = FriendEvent(
        friendId: 'f0',
        name: _longName,
        work: SharedWork(title: '$_longTitle 1', kind: 'movie', viewed: true),
        kind: FriendEventKind.watched,
        date: _now);
    await pumpAt(tester,
        _view(works: 2, events: 2, recommendations: 0, news: {event.key}),
        width: 360, scale: 1, height: 2400);
    expect(find.byType(FriendPoster), findsNWidgets(2));
  });

  testWidgets('with books alone there is nothing to choose', (tester) async {
    await pumpAt(tester, _view(events: 2), width: 360, scale: 1);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  forEachSize('works watched and wanted together',
      (tester, width, scale) async {
    await pumpAt(tester, _view(together: 4, works: 3, events: 2),
        width: width, scale: scale, height: 2400);
    expect(find.text('一緒に観たい'), findsOneWidget);
    expect(find.textContaining('さんが観ました'), findsNWidgets(3));
    expect(find.text('映画 · 2021 · ★4.5'), findsNWidgets(3));
  });

  testWidgets('8 events first, all of them on more', (tester) async {
    await pumpAt(tester, _view(), width: 412, scale: 1.0, height: 20000);
    // a jacket for each event, and for the picks beside each other
    Finder picks() => find.descendant(
        of: find.byType(RecommendationRow),
        matching: find.byType(FriendBookJacket));
    final beside = picks().evaluate().length;
    expect(beside, greaterThan(2));
    expect(find.byType(FriendBookJacket), findsNWidgets(8 + beside));
    await tester.tap(find.text('もっと見る'));
    await tester.pump();
    expect(find.byType(FriendBookJacket), findsNWidgets(30 + beside));

    // adding one is in what a press on it opens
    await tester.tap(picks().first);
    await tester.pumpAndSettle();
    expect(find.text('ほしい本に追加'), findsOneWidget);
    expect(find.text('興味なし'), findsOneWidget);
  });

  for (final theme in themes.entries) {
    testWidgets('readable in the ${theme.key} theme', (tester) async {
      await pumpAt(tester, _view(), width: 412, scale: 1.0, theme: theme.value);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  }

  testWidgets('a friend is read out by name and what is missing',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpAt(tester, _view(friends: 2), width: 412, scale: 1.0);
    // f0 has a card and a key, f1 waits for a key
    expect(find.bySemanticsLabel(_longName), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^友1、.+')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the next friend peeks out at the biggest text', (tester) async {
    await pumpAt(tester, _view(friends: 3), width: 320, scale: 2.0);
    final third = tester.getRect(find.byType(CircleAvatar).at(2));
    expect(third.left, lessThan(320));
  });

  test('friends\' books are never fetched from the network', () {
    final files = Directory('lib/ui/friends_screen')
        .listSync()
        .whereType<File>()
        // adding to wanted books downloads the cover, after asking
        .where((f) => !f.path.endsWith('friend_actions.dart'));
    for (final file in files) {
      final source = file.readAsStringSync();
      for (final word in [
        'NetworkImage',
        'CachedNetworkImage',
        // the network one, getCoverFile is the file of my own book
        'getCover(',
        'package:http',
        'Image.network',
      ]) {
        expect(source.contains(word), isFalse,
            reason: '${file.path} has $word');
      }
    }
  });
}
