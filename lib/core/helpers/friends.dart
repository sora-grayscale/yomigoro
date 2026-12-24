import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_year.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// The books put on my reading card besides the read ones and the ones
/// being read
class ShareScope {
  const ShareScope({
    this.toRead = false,
    this.unfinished = false,
    this.wanted = false,
    this.seenWorks = false,
    this.wantedWorks = false,
    this.streak = false,
  });

  /// 積読: for later and not wanted
  final bool toRead;
  final bool unfinished;

  /// ほしい: for later and wanted
  final bool wanted;

  /// 観た作品 and 観たい of the diary, off until they are chosen
  final bool seenWorks;
  final bool wantedWorks;

  /// つづいている日数, off until it is chosen
  final bool streak;

  bool get works => seenWorks || wantedWorks;

  /// Whether the diary tells some of it: days something was seen on count
  bool get ofDiary => works || streak;

  ShareScope copyWith({
    bool? toRead,
    bool? unfinished,
    bool? wanted,
    bool? seenWorks,
    bool? wantedWorks,
    bool? streak,
  }) =>
      ShareScope(
        toRead: toRead ?? this.toRead,
        unfinished: unfinished ?? this.unfinished,
        wanted: wanted ?? this.wanted,
        seenWorks: seenWorks ?? this.seenWorks,
        wantedWorks: wantedWorks ?? this.wantedWorks,
        streak: streak ?? this.streak,
      );

  @override
  bool operator ==(Object other) =>
      other is ShareScope &&
      other.toRead == toRead &&
      other.unfinished == unfinished &&
      other.wanted == wanted &&
      other.seenWorks == seenWorks &&
      other.wantedWorks == wantedWorks &&
      other.streak == streak;

  @override
  int get hashCode =>
      Object.hash(toRead, unfinished, wanted, seenWorks, wantedWorks, streak);

  bool includes(Book book) {
    if (book.deleted || hasTag(book, privateTag)) return false;
    switch (book.status) {
      case BookStatus.read:
      case BookStatus.inProgress:
        return true;
      case BookStatus.unfinished:
        return unfinished;
      case BookStatus.forLater:
        return hasTag(book, wantTag) ? wanted : toRead;
    }
  }
}

/// My streak as friends are told of it, null when nothing was read or seen
/// for a week
SharedStreak? sharedStreak(
    Iterable<ReadingLogEntry> log, DiaryFile diary, DateTime now) {
  final days = [...log.map((e) => e.day), ...daysSeen(diary)];
  final last = ReadingStreak(days, now.toLocal()).last;
  if (last == null) return null;
  final day = DateTime(last.year, last.month, last.day);
  // the days up to the last are the same however late it is sent
  final streak = SharedStreak(ReadingStreak(days, last).days, day);
  return streak.inLastWeek(now.toLocal()) ? streak : null;
}

/// My reading card with the books and works in the scope
ReadingCard buildCard(
  Iterable<Book> books, {
  required ShareScope scope,
  required DiaryFile diary,
  required Iterable<ReadingLogEntry> log,
  required String id,
  required String name,
  required DateTime now,
}) {
  final card = ReadingCard(
    fromId: id,
    fromName: name,
    updatedAt: now,
    books: books.where(scope.includes).map(CardBook.fromBook).toList(),
    works: diaryShare(
      diary,
      ReadingLogEntry.dayKey(now.toLocal()),
      seen: scope.seenWorks,
      wanted: scope.wantedWorks,
    ).take(maxCardWorks).toList(),
    streak: scope.streak ? sharedStreak(log, diary, now) : null,
  );
  // a card too big isn't sent at all, so the books go without the works
  return card.works.isEmpty || card.encode().length <= maxCardBytes
      ? card
      : ReadingCard(
          fromId: id,
          fromName: name,
          updatedAt: now,
          books: card.books,
          streak: card.streak);
}

/// Keys of a book to find the same book of a friend: the ISBN, and the
/// title (the series for a volume) with the author, as two editions
/// (e.g. 単行本 and 文庫) have different ISBNs. Books with a key in common
/// are the same book.
Set<String> matchKeys(Book book) => _keysCache[book] ??= _matchKeys(book);

// lists are built again and again with the same books
final _keysCache = Expando<Set<String>>();
final _seriesCache = Expando<_Series>();

class _Series {
  const _Series(this.key);
  final String? key;
}

Set<String> _matchKeys(Book book) {
  final keys = <String>{};

  final isbn = book.isbn?.trim();
  if (isbn != null && isbn.isNotEmpty) {
    keys.add(
        'isbn:${normalizeISBN(isbn) ?? isbn.replaceAll(RegExp(r'[\s-]'), '')}');
  }

  if (book.author.trim().isNotEmpty) {
    final series = book.seriesInfo;
    final key = seriesKeyOf(series.baseTitle, book.author);
    keys.add('ta:$key#${series.volume ?? ''}');
  }
  return keys;
}

/// The series of a volume, null for a book not in a series
String? seriesOf(Book book) =>
    (_seriesCache[book] ??= _Series(_seriesOf(book))).key;

String? _seriesOf(Book book) {
  final series = book.seriesInfo;
  if (series.volume == null || book.author.trim().isEmpty) return null;
  return seriesKeyOf(series.baseTitle, book.author);
}

/// Keys of all the books, to check if I have a book of a friend
Set<String> libraryKeys(Iterable<Book> books) => {
      for (final book in books)
        if (!book.deleted) ...matchKeys(book),
    };

/// Series with a volume in the library
Set<String> librarySeries(Iterable<Book> books) => {
      for (final book in books)
        if (!book.deleted) seriesOf(book),
    }.whereType<String>().toSet();

bool isInLibrary(
  CardBook book,
  Set<String> keys,
  Set<String> series,
) {
  if (matchKeys(book.book).any(keys.contains)) return true;
  final seriesKey = seriesOf(book.book);
  return seriesKey != null && series.contains(seriesKey);
}

/// A friend with their latest card
class FriendCard {
  const FriendCard({required this.friendId, required this.card});

  final String friendId;
  final ReadingCard card;

  String get name => card.fromName;
}

/// A book friends liked that I don't have
class Recommendation {
  Recommendation({required this.keys, required this.book, required this.from});

  /// The keys of the book (or the series) for all the friends, e.g. to
  /// hide it
  final Set<String> keys;

  /// The book to add, the first volume friends have for a series
  CardBook book;

  /// The friends who liked it
  final List<String> from;

  /// The highest rating, 0 for a favourite without a rating
  int rating = 0;
  DateTime? finishDate;

  /// The series name for a series, the title for a book
  String get title => isSeries
      ? book.book.seriesInfo.baseTitle
      : [book.title, book.subtitle]
          .whereType<String>()
          .where((e) => e.isNotEmpty)
          .join(' ');

  bool get isSeries => seriesOf(book.book) != null;
}

bool _liked(CardBook book) =>
    !book.wanted &&
    book.status != BookStatus.forLater &&
    ((book.rating ?? 0) >= 40 || book.favourite);

/// Books friends rated 4 or more, or marked as a favourite, that I don't
/// have. A series is one recommendation, with the first volume friends
/// have, and not shown if I have any volume of it.
List<Recommendation> recommendationsFor(
  Iterable<FriendCard> friends,
  Iterable<Book> library, {
  Set<String> hidden = const {},
}) {
  final keys = libraryKeys(library);
  final series = librarySeries(library);
  final byKey = <String, Recommendation>{};
  final found = <Recommendation>[];

  for (final friend in friends) {
    final books = friend.card.books;
    final firstVolumes = _firstVolumes(books);

    for (final book in books.where(_liked)) {
      if (isInLibrary(book, keys, series)) continue;

      final seriesKey = seriesOf(book.book);
      final bookKeys =
          seriesKey != null ? {'series:$seriesKey'} : matchKeys(book.book);
      if (bookKeys.isEmpty || bookKeys.any(hidden.contains)) continue;

      final toAdd = seriesKey != null ? firstVolumes[seriesKey]! : book;
      Recommendation? recommendation;
      for (final key in bookKeys) {
        recommendation ??= byKey[key];
      }
      if (recommendation == null) {
        recommendation =
            Recommendation(keys: {...bookKeys}, book: toAdd, from: []);
        found.add(recommendation);
      } else {
        recommendation.keys.addAll(bookKeys);
        final volume = toAdd.book.seriesInfo.volume;
        final current = recommendation.book.book.seriesInfo.volume;
        if (volume != null && current != null && volume < current) {
          recommendation.book = toAdd;
        }
      }
      for (final key in bookKeys) {
        byKey[key] = recommendation;
      }

      if (!recommendation.from.contains(friend.name)) {
        recommendation.from.add(friend.name);
      }
      final rating = book.rating ?? 0;
      if (rating > recommendation.rating) recommendation.rating = rating;
      final finished = book.finishDate;
      if (finished != null &&
          (recommendation.finishDate == null ||
              finished.isAfter(recommendation.finishDate!))) {
        recommendation.finishDate = finished;
      }
    }
  }

  return found
    ..sort((a, b) {
      final byFriends = b.from.length.compareTo(a.from.length);
      if (byFriends != 0) return byFriends;
      final byRating = b.rating.compareTo(a.rating);
      if (byRating != 0) return byRating;
      return (b.finishDate ?? DateTime(0))
          .compareTo(a.finishDate ?? DateTime(0));
    });
}

// the first volume of each series a friend has, but not a wanted one
Map<String, CardBook> _firstVolumes(List<CardBook> books) {
  final first = <String, CardBook>{};
  for (final book in books) {
    if (book.wanted) continue;
    final key = seriesOf(book.book);
    if (key == null) continue;
    final current = first[key];
    if (current == null ||
        book.book.seriesInfo.volume! < current.book.seriesInfo.volume!) {
      first[key] = book;
    }
  }
  return first;
}

/// The IDs of the friends who read or saw something in the last seven days,
/// as far as their cards tell
Set<String> activeThisWeek(Map<String, ReadingCard> cards,
    Iterable<FriendEvent> events, DateTime now) {
  bool lately(DateTime day) => SharedStreak(1, day).inLastWeek(now);
  return {
    for (final card in cards.entries)
      if (card.value.streak?.inLastWeek(now) ?? false) card.key,
    for (final event in events)
      if (cards.containsKey(event.friendId) && lately(event.date))
        event.friendId,
  };
}

enum FriendEventKind { started, finished, watched }

/// A friend started or finished a book, or watched a work
class FriendEvent {
  const FriendEvent({
    required this.friendId,
    required this.name,
    this.book,
    this.work,
    required this.kind,
    required this.date,
  }) : assert((book == null) != (work == null));

  final String friendId;
  final String name;
  final CardBook? book;
  final SharedWork? work;
  final FriendEventKind kind;
  final DateTime date;

  String get title => book?.title ?? work!.title;

  /// Tells it from the others, to know which ones were seen
  String get key => [
        friendId,
        kind.name,
        title,
        book?.subtitle ?? '',
        '${date.year}-${date.month}-${date.day}',
      ].join('|');
}

/// What friends started, finished or watched in the last [days] days, the latest
/// first. It's from the dates on the cards, so it's right from the first
/// card of a friend.
List<FriendEvent> friendEvents(
  Iterable<FriendCard> friends,
  DateTime now, {
  int days = 30,
}) {
  // a friend can be a day ahead, across the date line
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  // with today
  final since = DateTime(now.year, now.month, now.day - days + 1);
  bool recent(DateTime? date) =>
      date != null && !date.isBefore(since) && !date.isAfter(tomorrow);

  final events = <FriendEvent>[];
  for (final friend in friends) {
    for (final book in friend.card.books) {
      if (book.status == BookStatus.read && recent(book.finishDate)) {
        events.add(FriendEvent(
          friendId: friend.friendId,
          name: friend.name,
          book: book,
          kind: FriendEventKind.finished,
          date: book.finishDate!,
        ));
      } else if (book.status == BookStatus.inProgress &&
          recent(book.startDate)) {
        events.add(FriendEvent(
          friendId: friend.friendId,
          name: friend.name,
          book: book,
          kind: FriendEventKind.started,
          date: book.startDate!,
        ));
      }
    }
    for (final work in friend.card.works) {
      // a month or a year isn't of a day
      final date = work.date?.length == 10 ? DateTime.parse(work.date!) : null;
      if (recent(date)) {
        events.add(FriendEvent(
          friendId: friend.friendId,
          name: friend.name,
          work: work,
          kind: FriendEventKind.watched,
          date: date!,
        ));
      }
    }
  }
  return events..sort((a, b) => b.date.compareTo(a.date));
}

/// The volumes of a series on a card, or a book alone, seen as one
class CardSeries {
  CardSeries(this.books);

  /// In the order they were in, so the first is the one to show
  final List<CardBook> books;

  CardBook get first => books.first;
  bool get isSeries => books.length > 1;

  /// The name of the series, or that of the book
  String get title => isSeries
      ? first.book.seriesInfo.baseTitle
      : [first.title, first.subtitle]
          .whereType<String>()
          .where((e) => e.isNotEmpty)
          .join(' ');

  /// The best any of them got, 0 for none
  int get rating =>
      books.fold(0, (best, e) => (e.rating ?? 0) > best ? e.rating ?? 0 : best);
  bool get favourite => books.any((e) => e.favourite);
}

/// The books with the volumes of a series together, where the first of them
/// was
List<CardSeries> groupCardSeries(Iterable<CardBook> books) {
  final byKey = <String, CardSeries>{};
  final result = <CardSeries>[];
  for (final book in books) {
    final key = seriesOf(book.book);
    final known = key == null ? null : byKey[key];
    if (known != null) {
      known.books.add(book);
      continue;
    }
    final series = CardSeries([book]);
    if (key != null) byKey[key] = series;
    result.add(series);
  }
  return result;
}

/// The books of an author on a card; the name is empty for those of nobody
class CardAuthor {
  CardAuthor(this.name, this.books);

  final String name;
  final List<CardBook> books;
}

/// The books by who wrote them: the author read most first, as cards have
/// no readings to put the names in order by
List<CardAuthor> groupCardAuthors(Iterable<CardBook> books) {
  final byKey = <String, CardAuthor>{};
  for (final book in books) {
    final author = mainAuthor(book.book);
    byKey
        .putIfAbsent(
            author?.key ?? '', () => CardAuthor(author?.name ?? '', []))
        .books
        .add(book);
  }
  final nobody = byKey.remove('');
  final authors = byKey.values.toList();
  final order = {for (var i = 0; i < authors.length; i++) authors[i]: i};
  authors.sort((a, b) {
    final more = b.books.length.compareTo(a.books.length);
    return more != 0 ? more : order[a]!.compareTo(order[b]!);
  });
  return [...authors, if (nobody != null) nobody];
}

/// What a friend did with a book, a series or a work lately
class FriendDigestItem {
  FriendDigestItem(this.events);

  /// The one to show first
  final List<FriendEvent> events;

  FriendEvent get first => events.first;
}

/// What one friend did lately
class FriendDigest {
  FriendDigest(this.friendId, this.events, Set<String> news)
      : isNew = events.any((e) => news.contains(e.key)),
        items = _items(events, news);

  final String friendId;

  /// The latest first
  final List<FriendEvent> events;

  /// Whether some of it wasn't seen before
  final bool isNew;

  /// What is new first, with the volumes of a series as one
  final List<FriendDigestItem> items;

  DateTime get latest => events.first.date;

  int count(FriendEventKind kind) => events.where((e) => e.kind == kind).length;

  static List<FriendDigestItem> _items(
      List<FriendEvent> events, Set<String> news) {
    final bySeries = <String, FriendDigestItem>{};
    final items = <FriendDigestItem>[];
    for (final event in [
      ...events.where((e) => news.contains(e.key)),
      ...events.where((e) => !news.contains(e.key)),
    ]) {
      final book = event.book;
      final key = book == null ? null : seriesOf(book.book);
      final known = key == null ? null : bySeries[key];
      if (known != null) {
        known.events.add(event);
        continue;
      }
      final item = FriendDigestItem([event]);
      if (key != null) bySeries[key] = item;
      items.add(item);
    }
    return items;
  }
}

/// [events] (the latest first) by friend: those with news first, then the
/// one who did something last
List<FriendDigest> friendDigests(
    Iterable<FriendEvent> events, Set<String> news) {
  final byFriend = <String, List<FriendEvent>>{};
  for (final event in events) {
    byFriend.putIfAbsent(event.friendId, () => []).add(event);
  }
  final digests = [
    for (final each in byFriend.entries)
      FriendDigest(each.key, each.value, news),
  ];
  return [
    ...digests.where((e) => e.isNew),
    ...digests.where((e) => !e.isNew),
  ];
}

/// Books finished in the month of the card, as the card may be old
int finishedInCardMonth(ReadingCard card) {
  final date = card.updatedAt.toLocal();
  return card.books.where((e) {
    final finished = e.finishDate;
    return e.status == BookStatus.read &&
        finished != null &&
        finished.year == date.year &&
        finished.month == date.month;
  }).length;
}

/// How many times I finished books, to tell how many since I last sent
/// my card
int finishedCount(Iterable<Book> books) => books.where((e) => !e.deleted).fold(
    0, (sum, e) => sum + e.readings.where((r) => r.finishDate != null).length);

/// A friend's copy of a book
class FriendBook {
  const FriendBook({
    required this.friendId,
    required this.name,
    required this.book,
  });

  final String friendId;
  final String name;
  final CardBook book;
}

/// The friends with the same book on their card (#36), the ones reading
/// or finished first
List<FriendBook> friendsWithBook(Book book, Iterable<FriendCard> friends) {
  final keys = matchKeys(book);
  if (keys.isEmpty) return const [];

  int order(CardBook e) => const {
        BookStatus.inProgress: 0,
        BookStatus.read: 1,
        BookStatus.unfinished: 2,
        BookStatus.forLater: 3,
      }[e.status]!;

  final found = <FriendBook>[];
  for (final friend in friends) {
    // the one read before the one wanted, a friend may have two editions
    CardBook? best;
    for (final theirs in friend.card.books) {
      if (matchKeys(theirs.book).any(keys.contains) &&
          (best == null || order(theirs) < order(best))) {
        best = theirs;
      }
    }
    if (best != null) {
      found.add(FriendBook(
        friendId: friend.friendId,
        name: friend.name,
        book: best,
      ));
    }
  }
  return found..sort((a, b) => order(a.book).compareTo(order(b.book)));
}

/// The works of my diary, to look for those of friends in
class MyWorks {
  MyWorks(DiaryFile diary)
      : _wanted = diaryWanted(diary.works, diary.entries).toSet() {
    for (final row in diary.works) {
      final work = sharedWorkOf(row);
      final mine = MapEntry(row, work);
      if (work.wikidata != null) {
        (_byItem[work.wikidata!] ??= []).add(mine);
      }
      if (work.year != null) (_byTitle[_title(work)] ??= []).add(mine);
    }
  }

  // looked up rather than gone through: cards may have thousands
  final _byItem = <String, List<MapEntry<DiaryRow, SharedWork>>>{};
  final _byTitle = <String, List<MapEntry<DiaryRow, SharedWork>>>{};
  static String _title(SharedWork work) =>
      '${work.year} ${diaryFold(work.title)}';

  final Set<String> _wanted;
  final _found = <SharedWork, DiaryRow?>{};

  /// The one surely the same as [theirs], null when there is none
  DiaryRow? like(SharedWork theirs) => _found.putIfAbsent(theirs, () {
        DiaryRow? found;
        for (final mine in [
          ...?_byItem[theirs.wikidata],
          if (theirs.year != null) ...?_byTitle[_title(theirs)],
        ]) {
          if (!sameSharedWork(mine.value, theirs)) continue;
          // of two alike the one in the queue
          if (_wanted.contains(mine.key['id'])) return mine.key;
          found ??= mine.key;
        }
        return found;
      });

  bool wants(SharedWork theirs) => _wanted.contains(like(theirs)?['id']);
}

/// A work friends and I all want to see (一緒に観たい)
class WantedTogether {
  const WantedTogether(this.work, this.friends);

  /// The work in my diary
  final DiaryRow work;

  /// The names of the friends who want to see it
  final List<String> friends;
}

/// The works of my queue that are in that of friends too, those most want
/// first, then in my order
List<WantedTogether> wantedTogether(
    DiaryFile diary, Iterable<FriendCard> friends) {
  final mine = MyWorks(diary);
  final names = <Object?, List<String>>{};
  for (final friend in friends) {
    for (final work in friend.card.works) {
      if (!work.wanted || !mine.wants(work)) continue;
      final list = names.putIfAbsent(mine.like(work)!['id'], () => []);
      if (!list.contains(friend.name)) list.add(friend.name);
    }
  }
  final byId = {for (final work in diary.works) work['id']: work};
  final order = [
    for (final id in diaryWanted(diary.works, diary.entries))
      if (names[id] != null) id,
  ];
  return [for (final id in order) WantedTogether(byId[id]!, names[id]!)]
    ..sort((a, b) {
      final more = b.friends.length.compareTo(a.friends.length);
      return more != 0
          ? more
          : order.indexOf(a.work['id'] as String) -
              order.indexOf(b.work['id'] as String);
    });
}
