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

ReadingCard _card(int i, {SharedStreak? streak}) => ReadingCard(
      streak: streak,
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
  List<FriendEvent>? only,
  Set<String> news = const {},
  bool cards = true,
  SharedStreak? streak,
  String? nudge = '前回カードを送ってから3冊読み終えました',
}) {
  final list = [for (var i = 0; i < friends; i++) _friend(i, pubkey: 'k$i')];
  return FriendsView(
    news: news,
    friends: list,
    cards: {
      if (cards)
        for (var i = 0; i < friends; i++) 'f$i': _card(i, streak: streak)
    },
    together: [
      for (var i = 0; i < together; i++)
        WantedTogether(
            {'id': '$i', 'title': _longTitle, 'kind': 'movie', 'year': 2021},
            const [_longName, '友1']),
    ],
    events: only ??
        [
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
              kind:
                  i.isEven ? FriendEventKind.finished : FriendEventKind.started,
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

/// The friends, not the small faces of those of this week
final _blocks = find.byWidgetPredicate(
    (widget) => widget is CircleAvatar && widget.radius == 20);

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

  FriendEvent did(int friend, int book, {int daysAgo = 0}) {
    final now = DateTime.now();
    return FriendEvent(
      friendId: 'f$friend',
      name: _friend(friend).name,
      book: _book(book),
      kind: FriendEventKind.finished,
      date: DateTime(now.year, now.month, now.day - daysAgo),
    );
  }

  Finder names() => _blocks;
  final moreFriends = find.text('もっと見る');

  forEachSize('five friends first, and all of those with news',
      (tester, width, scale) async {
    final events = [for (var i = 0; i < 9; i++) did(i, 0, daysAgo: i)];
    await pumpAt(tester, _view(friends: 12, only: events, recommendations: 0),
        width: width, scale: scale, height: 6000);
    expect(names(), findsNWidgets(5));
    // the ones who did nothing too
    await tester.tap(moreFriends);
    await tester.pumpAndSettle();
    expect(names(), findsNWidgets(12));
    expect(moreFriends, findsNothing);

    await pumpAt(tester, const SizedBox(), width: width, scale: scale);
    final news = {for (final event in events.skip(2)) event.key};
    await pumpAt(tester,
        _view(friends: 12, only: events, recommendations: 0, news: news),
        width: width, scale: scale, height: 6000);
    expect(names(), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('when, how many, and what they thought of it', (tester) async {
    final now = DateTime.now();
    await pumpAt(
      tester,
      _view(friends: 1, recommendations: 0, only: [
        did(0, 1),
        did(0, 2, daysAgo: 1),
        FriendEvent(
          friendId: 'f0',
          name: _longName,
          work: SharedWork(
              title: '怪物', kind: 'movie', year: 2023, viewed: true, rating: 45),
          kind: FriendEventKind.watched,
          date: DateTime(now.year, now.month, now.day - 2),
        ),
      ]),
      width: 360,
      scale: 1,
    );
    expect(find.text(' · 今日'), findsOneWidget);
    expect(find.text('この30日で2冊読了・1本鑑賞'), findsOneWidget);
    expect(find.byType(FriendPoster), findsOneWidget);
    expect(find.text('★4.5'), findsOneWidget);
    expect(find.text('読了'), findsNWidgets(2));
    expect(find.text('一緒に観たい'), findsNothing);
  });

  testWidgets('a press on a cover opens the book, which can be wanted',
      (tester) async {
    await pumpAt(
        tester, _view(friends: 1, recommendations: 0, only: [did(0, 1)]),
        width: 360, scale: 1);
    await tester.tap(find.byType(FriendBookJacket));
    await tester.pumpAndSettle();
    expect(find.text('ほしい本に追加'), findsOneWidget);
    expect(find.text('興味なし'), findsNothing);
  });

  forEachSize('works wanted together, and picks of friends',
      (tester, width, scale) async {
    await pumpAt(tester, _view(together: 4, works: 3, events: 2),
        width: width, scale: scale, height: 2400);
    expect(find.text('一緒に観たい'), findsOneWidget);
    expect(find.byType(FriendPoster), findsNWidgets(3));

    // adding one is in what a press on it opens
    await tester.tap(find
        .descendant(
            of: find.byType(RecommendationRow),
            matching: find.byType(FriendBookJacket))
        .first);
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
    expect(find.bySemanticsLabel(RegExp('^$_longName、')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^友1、相手の')), findsOneWidget);
    semantics.dispose();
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

  forEachSize('the days in a row, and who read this week',
      (tester, width, scale) async {
    final now = DateTime.now();
    await pumpAt(
        tester,
        _view(
            friends: 7,
            events: 0,
            recommendations: 0,
            streak: SharedStreak(128, DateTime(now.year, now.month, now.day))),
        width: width,
        scale: scale,
        height: 1600);
    expect(find.text('この7日間に、7人が読んだり観たりしました'), findsOneWidget);
    expect(
        find.textContaining('128日つづいています', findRichText: true), findsWidgets);
    // there is something of them
    expect(find.textContaining('この30日間の記録はありません', findRichText: true),
        findsNothing);
  });

  testWidgets('one that ended is not told of', (tester) async {
    final now = DateTime.now();
    await pumpAt(
        tester,
        _view(
            friends: 2,
            events: 0,
            recommendations: 0,
            streak:
                SharedStreak(128, DateTime(now.year, now.month, now.day - 5))),
        width: 360,
        scale: 1,
        height: 1600);
    expect(find.textContaining('128', findRichText: true), findsNothing);
    // nor that there was nothing
    // the other waits for a key, which is told instead
    expect(find.textContaining('5日前'), findsOneWidget);
    expect(find.textContaining('この30日間の記録はありません', findRichText: true),
        findsNothing);
    expect(find.text('この7日間に、2人が読んだり観たりしました'), findsOneWidget);
  });
}
