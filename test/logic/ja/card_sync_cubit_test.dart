import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/core/nostr/event.dart';
import 'package:openreads/core/nostr/keys.dart';
import 'package:openreads/core/nostr/prekeys.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/logic/ja/card_sync_engine.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/core/helpers/sealed_card.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/resources/repository.dart';

import '../../ui/harness.dart' show MemoryStorage;

class _Prekeys implements PrekeyStore {
  @override
  Future<List<Prekey>> load() async => [];
  @override
  Future<void> save(List<Prekey> keys) async {}
}

/// Tells which cards would have been sent
class _Engine extends CardSyncEngine {
  _Engine() : super(prekeys: _Prekeys());

  void Function()? meanwhile;
  final sent = <ReadingCard>[];
  var runs = 0;
  String? error;
  DateTime Function() clock = DateTime.now;

  @override
  Future<CardSyncState> run(
    CardSyncState state, {
    required String identityPrivateKey,
    required String identityPublicKey,
    required ReadingCard card,
    required String cardHash,
    required List<String> friendKeys,
    required Future<void> Function(List<OpenedCard> cards) onCards,
    bool Function()? cancelled,
    bool atOnce = false,
  }) async {
    runs++;
    meanwhile?.call();
    meanwhile = null;
    if (!cancelled!()) sent.add(card);
    return state.copyWith(lastRun: clock(), lastError: error);
  }
}

class _Log extends Fake implements Repository {
  _Log(this.rows);
  final List<ReadingLogEntry> rows;
  @override
  Future<List<ReadingLogEntry>> getReadingLog() async => rows;
}

class _Store implements DiaryStore {
  @override
  Future<DiaryFile> read() async => _diary();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DiaryFile _diary({bool hidden = false}) => DiaryFile([
      {
        'id': '00000000-0000-4000-8000-000000000001',
        'kind': 'movie',
        'title': '怪物',
        'created': '2026-12-01T00:00:00Z',
        'updated': '2026-12-01T00:00:00Z',
        'wanted': '2026-12-02T00:00:00Z',
        if (hidden) 'private': true,
      },
    ], const []);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Engine engine;
  late CardSyncCubit sync;
  late FriendsCubit friends;
  var shelf = <Book>[];
  var now = DateTime.utc(2026, 12, 22, 12);
  const wanted = ShareScope(wantedWorks: true);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    HydratedBloc.storage = MemoryStorage();
    shelf = [];
    now = DateTime.utc(2026, 12, 22, 12);
    engine = _Engine()..clock = () => now;
    sync = CardSyncCubit(engine: engine, clock: () => now)..setEnabled(true);
    friends = FriendsCubit()
      ..emit(FriendsState(scope: wanted, friends: [
        Friend(
            friendId: 'f',
            cardId: 'c',
            name: '春',
            updatedAt: DateTime(2026),
            bookCount: 0,
            pubkey: publicKeyOf(generatePrivateKey())),
      ]));
  });
  tearDown(() async {
    await sync.close();
    await friends.close();
  });

  Future<void> run({bool atOnce = false}) => sync.sync(
      now: atOnce,
      friends: friends,
      books: () async => shelf,
      minInterval: Duration.zero);

  // first, as the diary stays read for the tests after it
  test('while the diary is not read, cards are got but none is sent', () async {
    final wait = CardSyncCubit.diaryWait;
    CardSyncCubit.diaryWait = const Duration(milliseconds: 10);
    addTearDown(() => CardSyncCubit.diaryWait = wait);
    await run();
    expect(engine.runs, 1);
    expect(engine.sent, isEmpty);
    expect(sync.state.cardHash, isNull);
    expect(sync.state.lastError, isNotNull);
  });

  group('with the diary read', () {
    setUp(() {
      Diary.store = _Store();
      return Diary.load();
    });

    test('the works chosen are sent', () async {
      await run();
      expect(engine.sent.single.works.single.title, '怪物');
      expect(engine.runs, 1);
    });

    // what is under way sends nothing more, and what is chosen now goes
    // five minutes later
    Future<void> thenLater(void Function() change) async {
      engine.meanwhile = () {
        change();
        sync.cardChanged();
      };
      await run();
      expect(engine.sent, isEmpty);
      expect(sync.dueAt, now.add(const Duration(minutes: 5)));
      now = now.add(const Duration(minutes: 5));
      await run();
      expect(sync.dueAt, isNull);
    }

    test('the streak waits for the log to be read, then goes', () async {
      friends.setScope(const ShareScope(streak: true));
      final wait = CardSyncCubit.diaryWait;
      CardSyncCubit.diaryWait = const Duration(milliseconds: 10);
      addTearDown(() => CardSyncCubit.diaryWait = wait);
      await run();
      expect(engine.sent, isEmpty);
      ReadingLog.repository = _Log([
        ReadingLogEntry(
            bookId: 1, day: DateTime(2026, 12, 22), fromPage: 0, toPage: 9),
      ]);
      addTearDown(() {
        ReadingLog.repository = null;
        ReadingLog.entries.value = const [];
      });
      await ReadingLog.load();
      await run();
      expect(engine.sent.single.streak!.days, 1);
      expect(engine.sent.single.works, isEmpty);
    });

    test('a scope turned off during a run is not sent', () async {
      await thenLater(() => friends.setScope(const ShareScope()));
      expect(engine.sent.single.works, isEmpty);
    });

    test('a work hidden during a run is not sent', () async {
      await thenLater(() => Diary.current.value = _diary(hidden: true));
      expect(engine.sent.single.works, isEmpty);
    });

    test('a name changed during a run is not sent', () async {
      await thenLater(() => friends.setMyName('仮'));
      expect(engine.sent.single.fromName, '仮');
    });

    test('a book made private during a run is not sent', () async {
      Book book(String? tags) => Book(
          title: '本',
          author: '人',
          status: BookStatus.read,
          tags: tags,
          readings: const [],
          dateAdded: DateTime(2026),
          dateModified: DateTime(2026));
      shelf = [book(null)];
      await thenLater(() => shelf = [book(privateTag)]);
      expect(engine.sent.single.books, isEmpty);
    });

    test('a friend removed during a run gets nothing', () async {
      engine.meanwhile = () => friends.emit(const FriendsState(scope: wanted));
      await run();
      expect(engine.sent, isEmpty);
    });

    test('many changes go at once, five minutes after the last', () async {
      sync.cardChanged();
      now = now.add(const Duration(minutes: 4));
      sync.cardChanged();
      now = now.add(const Duration(minutes: 4));
      // the app came back: cards of friends are got, mine still waits
      await run();
      expect(engine.runs, 1);
      expect(engine.sent, isEmpty);
      now = now.add(const Duration(minutes: 1));
      expect(sync.dueAt, now);
      await run();
      expect(engine.sent, hasLength(1));
      expect(sync.dueAt, isNull);
    });

    test('at once when it is asked for', () async {
      sync.cardChanged();
      await run(atOnce: true);
      expect(engine.sent, hasLength(1));
      expect(sync.dueAt, isNull);
    });

    test('nothing goes on its own while it is being chosen', () async {
      sync
        ..cardChanged()
        ..hold();
      now = now.add(const Duration(hours: 1));
      await run();
      expect(engine.sent, isEmpty);
      sync.release();
      expect(sync.dueAt, now.add(const Duration(minutes: 5)));
      // looked at only, there is nothing to send
      await run(atOnce: true);
      sync
        ..hold()
        ..release();
      expect(sync.dueAt, isNull);
    });

    test('leaving the page leaves alone what was asked to go at once',
        () async {
      sync
        ..hold()
        ..cardChanged();
      engine.meanwhile = sync.release;
      await run(atOnce: true);
      expect(engine.sent, hasLength(1));
    });

    test('a choice cut short with the app has its time again', () async {
      sync
        ..hold()
        ..cardChanged();
      final kept = sync.toJson(sync.state)!;
      now = now.add(const Duration(hours: 1));
      final again = CardSyncCubit(engine: engine, clock: () => now);
      addTearDown(again.close);
      again
        ..emit(again.fromJson(kept)!)
        ..started();
      expect(again.state.choosing, isFalse);
      expect(again.dueAt, now.add(const Duration(minutes: 5)));
    });

    test('a change is due till each friend was sent it by a relay', () {
      final far = unixSeconds(now) + 1000;
      final state = CardSyncState(friendPrekeys: {
        'a': FriendPrekey('k', 1, far),
        'b': FriendPrekey('k', 1, far),
        'off': FriendPrekey('', 1, far),
      }, sent: {
        'a|one': SentCard('new', 'k', now),
        'a|two': SentCard('old', 'k', now),
        'b|one': SentCard('old', 'k', now),
      });
      expect(state.delivered('new', ['a', 'off']), isTrue);
      // changed back to it: what was sent before does not count
      expect(
          state
              .copyWith(cardChangedAt: now.add(const Duration(minutes: 1)))
              .delivered('new', ['a']),
          isFalse);
      // blocked relays were passed over without an error
      expect(
          CardSyncState(writeBlockedUntil: {'one': now})
              .delivered('new', ['a']),
          isFalse);
      expect(state.delivered('new', ['a', 'b']), isFalse);
    });

    test('one that failed is tried again, not on and on', () async {
      sync.cardChanged();
      now = now.add(const Duration(minutes: 5));
      engine.error = 'down';
      await run();
      expect(sync.dueAt, now.add(const Duration(minutes: 15)));
      // kept when the app is closed
      expect(sync.fromJson(sync.toJson(sync.state)!)!.changedAt,
          sync.state.changedAt);
    });
  });
}
