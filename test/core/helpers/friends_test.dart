import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/model/reading_log_entry.dart';

Book _mine(
  String title, {
  String author = '吾峠呼世晴',
  String? isbn,
  BookStatus status = BookStatus.read,
  String? tags,
  bool deleted = false,
  List<Reading> readings = const [],
}) =>
    Book(
      title: title,
      author: author,
      isbn: isbn,
      status: status,
      tags: tags,
      deleted: deleted,
      readings: readings,
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

CardBook _theirs(
  String title, {
  String author = '吾峠呼世晴',
  String? isbn,
  BookStatus status = BookStatus.read,
  int? rating,
  bool favourite = false,
  bool wanted = false,
  DateTime? start,
  DateTime? finish,
}) =>
    CardBook(
      title: title,
      author: author,
      isbn: isbn,
      status: status,
      rating: rating,
      favourite: favourite,
      wanted: wanted,
      startDate: start,
      finishDate: finish,
    );

FriendCard _friend(String name, List<CardBook> books, {DateTime? updated}) =>
    FriendCard(
      friendId: name,
      card: ReadingCard(
        fromId: '0123456789abcdef0123456789abcdef',
        fromName: name,
        updatedAt: updated ?? DateTime(2026, 12, 9),
        books: books,
      ),
    );

void main() {
  group('buildCard', () {
    test('shares read books and books being read by default', () {
      final books = [
        _mine('読了'),
        _mine('読書中', status: BookStatus.inProgress),
        _mine('積読', status: BookStatus.forLater),
        _mine('ほしい', status: BookStatus.forLater, tags: 'ほしい'),
        _mine('中断', status: BookStatus.unfinished),
        _mine('非公開', tags: '非公開'),
        _mine('削除', deleted: true),
      ];
      List<String> titles(ShareScope scope) => buildCard(
            books,
            log: const [],
            diary: const DiaryFile([], []),
            scope: scope,
            id: 'id',
            name: 'me',
            now: DateTime(2026),
          ).books.map((e) => e.title).toList();

      expect(titles(const ShareScope()), ['読了', '読書中']);
      expect(
        titles(const ShareScope(toRead: true, unfinished: true, wanted: true)),
        ['読了', '読書中', '積読', 'ほしい', '中断'],
      );
      expect(titles(const ShareScope(wanted: true)), ['読了', '読書中', 'ほしい']);
    });
  });

  group('works of the diary', () {
    const id = '00000000-0000-4000-8000-00000000000';
    DiaryRow work(int n, String title,
            [Map<String, Object?> more = const {}]) =>
        {
          'id': '$id$n',
          'kind': 'movie',
          'title': title,
          'created': '2026-12-01T00:00:00Z',
          'updated': '2026-12-01T00:00:00Z',
          ...more,
        };
    final diary = DiaryFile([
      work(1, '怪物', {
        'year': 2023,
        'creators': '秘密の監督',
        'original_title': '秘密の原題',
        'external_ids': {'wikidata': 'Q1', 'netflix': '秘密の番号'},
      }),
      work(2, '秘密の作品', {'private': true, 'wanted': '2026-12-02T00:00:00Z'}),
      work(3, '観たい映画', {'year': 2024, 'wanted': '2026-12-02T00:00:00Z'}),
    ], [
      for (final n in [1, 2])
        {
          'id': '${id.substring(0, 34)}2$n',
          'work_id': '$id$n',
          'type': 'viewing',
          'date': '2026-12-10',
          'rating': 40,
          'text': '秘密の感想',
          'place': '秘密の場所',
          'with_whom': '秘密の人',
          'part': '秘密の話',
          'created': '2026-12-10T00:00:00Z',
          'updated': '2026-12-10T00:00:00Z',
        },
    ]);
    ReadingCard card(ShareScope scope) => buildCard(
          [_mine('読了')],
          scope: scope,
          log: const [],
          diary: diary,
          id: '0' * 32,
          name: 'me',
          now: DateTime(2026, 12, 22),
        );

    test('nothing until it is chosen, the card as it was before', () {
      expect(card(const ShareScope()).toJson().containsKey('works'), isFalse);
    });

    test('nothing that was not told of is anywhere in the card', () {
      final all = card(const ShareScope(seenWorks: true, wantedWorks: true));
      final text = utf8.decode(all.encode());
      expect(text, isNot(contains('秘密')));
      expect(text, contains('怪物'));
      final read = ReadingCard.decode(all.encode());
      expect([for (final e in read.works) e.toJson()],
          [for (final e in all.works) e.toJson()]);
      expect(read.works.map((e) => e.title), ['怪物', '観たい映画']);
      // the time it is sent doesn't lose them
      expect(read.at(DateTime(2027)).works, read.works);
    });

    test('works of a broken or strange card are cut or left out', () {
      final json = card(const ShareScope()).toJson();
      ReadingCard read(Object works) => ReadingCard.decode(
          utf8.encode(jsonEncode({...json, 'works': works})));
      expect(read('x').works, isEmpty);
      final works = read([
        {'t': '', 'k': 'movie', 'v': true},
        {'t': 'a', 'k': 'other', 'v': true},
        {'t': 'b', 'k': 'movie'},
        {'t': 'c', 'k': 'movie', 'w': true, 'r': 40, 'd': '2026-12-01'},
        {
          't': 'd' * 900,
          'k': 'anime',
          'v': true,
          'q': '../../x',
          'd': '2026-02-31',
          'r': 99,
          'y': 0,
        },
      ]).works;
      expect(works.map((e) => e.title.substring(0, 1)), ['c', 'd']);
      // of one only wanted, nothing of seeing it
      expect(
          works[0].toJson(), {'title': 'c', 'kind': 'movie', 'wanted': true});
      expect(works[1].title.length, lessThanOrEqualTo(300));
      expect(works[1].wikidata, isNull);
      expect(works[1].date, isNull);
      expect(works[1].rating, isNull);
      expect(works[1].year, isNull);
      expect(
          read([
            for (var i = 0; i < 3000; i++) {'t': '$i', 'k': 'movie', 'v': true}
          ]).works,
          hasLength(maxCardWorks));
    });

    FriendCard friend(String name, List<SharedWork> works) => FriendCard(
          friendId: name,
          card: ReadingCard(
              fromId: name,
              fromName: name,
              updatedAt: DateTime(2026, 12, 22),
              books: const [],
              works: works),
        );

    test('what friends and I want to see, those most want first', () {
      final mine = DiaryFile([
        work(4, 'A', {'year': 2020, 'wanted': '2026-12-02T00:00:00Z'}),
        work(5, 'B', {'year': 2021, 'wanted': '2026-12-01T00:00:00Z'}),
        work(6, 'C', {'year': 2022}),
      ], const []);
      SharedWork want(String title, int year, [bool wanted = true]) =>
          SharedWork(
              title: title,
              kind: 'movie',
              year: year,
              wanted: wanted,
              viewed: !wanted);
      final together = wantedTogether(mine, [
        friend('春', [want('A', 2020), want('B', 2021), want('C', 2022)]),
        friend('夏', [want('B', 2021), want('A', 2020, false), want('A', 1990)]),
      ]);
      expect(together.map((e) => e.work['title']), ['B', 'A']);
      expect(together.map((e) => e.friends), [
        ['春', '夏'],
        ['春'],
      ]);
    });

    test('works watched are in the feed, by day, only of known days', () {
      SharedWork seen(String title, String? date) =>
          SharedWork(title: title, kind: 'movie', viewed: true, date: date);
      final events = friendEvents([
        friend('春', [
          seen('古い', '2026-10-01'),
          seen('月だけ', '2026-12'),
          seen('なし', null),
          seen('新しい', '2026-12-20'),
        ]),
      ], DateTime(2026, 12, 22));
      expect(events.map((e) => e.title), ['新しい']);
      expect(events.single.kind, FriendEventKind.watched);
    });
  });

  group('matchKeys', () {
    test('the same book with another ISBN matches by title and author', () {
      final mine = matchKeys(_mine('コンビニ人間', author: '村田沙耶香', isbn: '1'));
      final theirs =
          matchKeys(_theirs('コンビニ人間', author: '村田 沙耶香 著', isbn: '2').book);
      expect(mine.intersection(theirs), isNotEmpty);
    });

    test('ISBN-10 and ISBN-13 match', () {
      final mine = matchKeys(_mine('a', author: '', isbn: '4088807235'));
      final theirs =
          matchKeys(_theirs('b', author: '', isbn: '978-4-08-880723-2').book);
      expect(mine.intersection(theirs), isNotEmpty);
    });

    test('other volumes of a series don\'t match', () {
      final mine = matchKeys(_mine('鬼滅の刃 1'));
      final theirs = matchKeys(_theirs('鬼滅の刃 2').book);
      expect(mine.intersection(theirs), isEmpty);
    });
  });

  group('recommendationsFor', () {
    test('books rated 4 or more or favourites I don\'t have', () {
      final friend = _friend('A', [
        _theirs('良い本', author: 'x', rating: 40),
        _theirs('好きな本', author: 'y', favourite: true),
        _theirs('普通の本', author: 'z', rating: 30),
        _theirs('持っている本', author: 'w', rating: 50),
        _theirs('ほしい本', author: 'v', rating: 50, wanted: true),
        _theirs('積読', author: 'u', status: BookStatus.forLater, rating: 50),
      ]);
      final found = recommendationsFor(
        [friend],
        [_mine('持っている本', author: 'w', status: BookStatus.forLater)],
      );
      expect(found.map((e) => e.title), ['良い本', '好きな本']);
    });

    test('a series is one recommendation from the first volume', () {
      final friend = _friend('A', [
        _theirs('鬼滅の刃 3', rating: 50),
        _theirs('鬼滅の刃 2', rating: 40),
        _theirs('鬼滅の刃 1'),
      ]);
      final found = recommendationsFor([friend], []);
      expect(found, hasLength(1));
      expect(found.single.isSeries, isTrue);
      expect(found.single.book.title, '鬼滅の刃 1');
      expect(found.single.rating, 50);
    });

    test('the first volume any friend has', () {
      final a = _friend('A', [_theirs('鬼滅の刃 5', rating: 50)]);
      final b = _friend('B', [
        _theirs('鬼滅の刃 2', rating: 40),
        _theirs('鬼滅の刃 1'),
      ]);
      final found = recommendationsFor([a, b], []);
      expect(found.single.book.title, '鬼滅の刃 1');
      expect(found.single.from, ['A', 'B']);
    });

    test('the same ISBN with another title is one recommendation', () {
      final a = _friend('A', [
        _theirs('コンビニ人間', author: '村田沙耶香', isbn: '9784167911300', rating: 50),
      ]);
      final b = _friend('B', [
        _theirs('コンビニ人間（文春文庫）',
            author: '村田沙耶香', isbn: '9784167911300', rating: 40),
      ]);
      final found = recommendationsFor([a, b], []);
      expect(found, hasLength(1));
      expect(found.single.from, ['A', 'B']);
      expect(recommendationsFor([b], [], hidden: found.single.keys), isEmpty);
    });

    test('not a series I have a volume of', () {
      final friend = _friend('A', [_theirs('鬼滅の刃 5', rating: 50)]);
      expect(recommendationsFor([friend], [_mine('鬼滅の刃 1')]), isEmpty);
    });

    test('books liked by more friends first, and hidden ones are left out', () {
      final a = _friend('A', [
        _theirs('一人', author: 'x', rating: 50),
        _theirs('二人', author: 'y', rating: 40),
      ]);
      final b = _friend('B', [_theirs('二人', author: 'y', rating: 40)]);

      final found = recommendationsFor([a, b], []);
      expect(found.map((e) => e.title), ['二人', '一人']);
      expect(found.first.from, ['A', 'B']);

      final hidden = recommendationsFor([a, b], [], hidden: found.first.keys);
      expect(hidden.map((e) => e.title), ['一人']);
    });
  });

  group('friendEvents', () {
    test('books finished or started in the last 30 days, latest first', () {
      final friend = _friend('A', [
        _theirs('読了', finish: DateTime(2026, 12, 1)),
        _theirs('古い', finish: DateTime(2026, 10, 1)),
        _theirs('読書中',
            status: BookStatus.inProgress, start: DateTime(2026, 12, 5)),
        _theirs('積読',
            status: BookStatus.forLater, start: DateTime(2026, 12, 6)),
      ]);
      final events = friendEvents([friend], DateTime(2026, 12, 9, 12));
      expect(events.map((e) => e.title), ['読書中', '読了']);
      expect(events.first.kind, FriendEventKind.started);
      expect(events.last.kind, FriendEventKind.finished);
    });
  });

  test('friends with the same book, the ones reading first', () {
    final a = _friend('A', [_theirs('鬼滅の刃 1', finish: DateTime(2026))]);
    final b = _friend('B', [
      _theirs('鬼滅の刃 2'),
      _theirs('鬼滅の刃 1', status: BookStatus.inProgress),
    ]);
    final c = _friend('C', [_theirs('鬼滅の刃 2')]);
    final found = friendsWithBook(_mine('鬼滅の刃 1'), [a, b, c]);
    expect(found.map((e) => e.name), ['B', 'A']);
  });

  test('a friend with two editions shows the one read', () {
    final a = _friend('A', [
      _theirs('コンビニ人間',
          author: '村田沙耶香',
          isbn: '1',
          wanted: true,
          status: BookStatus.forLater),
      _theirs('コンビニ人間', author: '村田沙耶香', isbn: '2'),
    ]);
    final found =
        friendsWithBook(_mine('コンビニ人間', author: '村田沙耶香', isbn: '3'), [a]);
    expect(found.single.book.status, BookStatus.read);
  });

  test('books finished in the month of the card', () {
    final friend = _friend(
        'A',
        [
          _theirs('a', finish: DateTime(2026, 11, 30)),
          _theirs('b', finish: DateTime(2026, 11, 2)),
          _theirs('c', finish: DateTime(2026, 10, 30)),
        ],
        updated: DateTime(2026, 11, 30, 12));
    expect(finishedInCardMonth(friend.card), 2);
  });

  test('finished count counts every reading of books not deleted', () {
    expect(
      finishedCount([
        _mine('a', readings: [
          Reading(finishDate: DateTime(2026)),
          Reading(finishDate: DateTime(2026, 2)),
        ]),
        _mine('b', readings: [Reading(startDate: DateTime(2026))]),
        _mine('c',
            deleted: true, readings: [Reading(finishDate: DateTime(2026))]),
      ]),
      2,
    );
  });

  group('friendDigests', () {
    final now = DateTime(2026, 12, 24);
    List<FriendEvent> events(Map<String, List<CardBook>> books) =>
        friendEvents([
          for (final each in books.entries) _friend(each.key, each.value),
        ], now);

    test('one for each friend, the latest first, volumes as one', () {
      final all = events({
        '春': [
          _theirs('鬼滅の刃 1', finish: DateTime(2026, 12, 1)),
          _theirs('鬼滅の刃 2', finish: DateTime(2026, 12, 3)),
          _theirs('こころ', author: '夏目漱石', finish: DateTime(2026, 12, 2)),
          _theirs('鬼滅の刃 3',
              status: BookStatus.inProgress, start: DateTime(2026, 12, 4)),
        ],
        '夏': [_theirs('三四郎', finish: DateTime(2026, 12, 20))],
        // too long ago
        '秋': [_theirs('門', finish: DateTime(2026, 1, 20))],
      });
      final digests = friendDigests(all, const {});
      expect(digests.map((e) => e.friendId), ['夏', '春']);
      expect(digests.first.latest, DateTime(2026, 12, 20));
      expect(digests.any((e) => e.isNew), isFalse);

      final haru = digests.last;
      expect(haru.count(FriendEventKind.finished), 3);
      expect(haru.count(FriendEventKind.started), 1);
      expect(haru.count(FriendEventKind.watched), 0);
      expect(haru.items.map((e) => e.first.title), ['鬼滅の刃 3', 'こころ']);
      expect(haru.items.first.events, hasLength(3));
    });

    test('news come first, of the friends and of what they did', () {
      final all = events({
        '春': [
          _theirs('門', author: '夏目漱石', finish: DateTime(2026, 12, 3)),
          _theirs('こころ', author: '夏目漱石', finish: DateTime(2026, 12, 1)),
        ],
        '夏': [_theirs('三四郎', finish: DateTime(2026, 12, 20))],
      });
      final digests =
          friendDigests(all, {all.firstWhere((e) => e.title == 'こころ').key});
      expect(digests.map((e) => e.friendId), ['春', '夏']);
      expect(digests.first.isNew, isTrue);
      expect(digests.first.items.map((e) => e.first.title), ['こころ', '門']);
      // when they did something last, new or not
      expect(digests.first.latest, DateTime(2026, 12, 3));
    });
  });

  test('the volumes of a series are where the first of them was', () {
    final books = [
      _theirs('鬼滅の刃 3', rating: 40),
      _theirs('こころ', author: '夏目漱石', favourite: true),
      _theirs('鬼滅の刃 1', rating: 50),
      // nobody's, so not known to be of one series
      _theirs('辞典 1', author: ''),
      _theirs('辞典 2', author: ''),
    ];
    final series = groupCardSeries(books);
    expect(series.map((e) => e.title), ['鬼滅の刃', 'こころ', '辞典 1', '辞典 2']);
    expect(series.first.books, [books[0], books[2]]);
    expect(series.first.rating, 50);
    expect(series.first.isSeries, isTrue);
    expect(series[1].favourite, isTrue);
  });

  test('the author read most is first, nobody last', () {
    final authors = groupCardAuthors([
      _theirs('辞典', author: ''),
      _theirs('銀河鉄道の夜', author: '宮沢 賢治'),
      _theirs('門', author: '夏目漱石'),
      _theirs('こころ', author: '夏目 漱石 著'),
    ]);
    expect(authors.map((e) => e.name), ['夏目漱石', '宮沢 賢治', '']);
    expect(authors.first.books, hasLength(2));
  });

  group('the streak', () {
    final now = DateTime(2026, 12, 24, 21);
    ReadingLogEntry read(int ago) => ReadingLogEntry(
        bookId: 7, day: DateTime(2026, 12, 24 - ago), fromPage: 11, toPage: 46);
    ReadingCard card(List<int> ago,
            {bool streak = true, DiaryFile? diary, DateTime? at}) =>
        buildCard(
          [_mine('読了')],
          scope: ShareScope(streak: streak),
          diary: diary ?? const DiaryFile([], []),
          log: ago.map(read).toList(),
          id: '0' * 32,
          name: 'me',
          now: at ?? now,
        );

    test('only when chosen, only the number and the last day', () {
      expect(
          card([0, 1], streak: false).toJson().containsKey('streak'), isFalse);
      final json = card([1, 2, 4, 20]).toJson();
      expect(json['streak'], {'d': 3, 'l': '2026-12-23'});
      final back = ReadingCard.decode(card([1, 2, 4]).encode());
      expect(back.streak!.days, 3);
      expect(back.at(DateTime(2027)).streak!.last, DateTime(2026, 12, 23));
    });

    test('the same however late it is sent, gone after a week', () {
      for (var later = 0; later < 7; later++) {
        expect(
            card([0, 1], at: DateTime(2026, 12, 24 + later)).streak!.days, 2);
      }
      expect(card([0, 1], at: DateTime(2026, 12, 31)).streak, isNull);
      expect(card([]).streak, isNull);
    });

    test('days something was seen on count', () {
      final diary = DiaryFile(const [], [
        {'type': 'viewing', 'date': '2026-12-22', 'work_id': 'a'},
      ]);
      expect(card([0], diary: diary).streak!.days, 2);
    });

    test('an old card tells nothing of today', () {
      SharedStreak ended(int ago, [int days = 5]) =>
          SharedStreak(days, DateTime(2026, 12, 24 - ago));
      expect([for (var i = -2; i < 6; i++) ended(i).goesOn(now)],
          [false, true, true, true, true, true, false, false]);
      expect(ended(0, 1).goesOn(now), isFalse);
      expect(ended(6).inLastWeek(now), isTrue);
      expect(ended(7).inLastWeek(now), isFalse);
      expect(ended(1).isToday(now), isFalse);
    });

    test('a strange one is left out, the card stays', () {
      final json = card([0]).toJson();
      for (final streak in [
        'x',
        {'d': 3},
        {'d': -1, 'l': '2026-12-24'},
        {'d': 3, 'l': '2026-02-31'},
        {'d': 1e9, 'l': '2026-12-24'},
      ]) {
        final read = ReadingCard.decode(
            utf8.encode(jsonEncode({...json, 'streak': streak})));
        expect(read.streak, isNull);
        expect(read.books, hasLength(1));
      }
    });

    test('those who read this week, by their streak or their news', () {
      ReadingCard of(SharedStreak? streak) => ReadingCard(
          fromId: '0' * 32,
          fromName: '春',
          updatedAt: now,
          books: const [],
          streak: streak);
      final cards = {
        'a': of(SharedStreak(1, DateTime(2026, 12, 20))),
        'b': of(SharedStreak(9, DateTime(2026, 12, 10))),
        'c': of(null),
        'd': of(null),
      };
      FriendEvent event(String id, int day) => FriendEvent(
          friendId: id,
          name: '春',
          book: CardBook(title: '本', author: '人', status: BookStatus.read),
          kind: FriendEventKind.finished,
          date: DateTime(2026, 12, day));
      expect(
          activeThisWeek(
              cards, [event('c', 18), event('d', 17), event('gone', 24)], now),
          {'a', 'c'});
    });
  });
}
