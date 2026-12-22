import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:openreads/core/helpers/friends.dart';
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
import 'package:openreads/model/reading_card.dart';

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
  }) async {
    runs++;
    meanwhile?.call();
    meanwhile = null;
    if (!cancelled!()) sent.add(card);
    return state;
  }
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
  const wanted = ShareScope(wantedWorks: true);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    HydratedBloc.storage = MemoryStorage();
    engine = _Engine();
    sync = CardSyncCubit(engine: engine)..setEnabled(true);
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

  Future<void> run() => sync.sync(
      friends: friends,
      books: Future.value(const []),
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

    test('a scope turned off during a run is not sent, but what is chosen now',
        () async {
      engine.meanwhile = () => friends.setScope(const ShareScope());
      await run();
      expect(engine.sent.single.works, isEmpty);
    });

    test('a work hidden during a run is not sent', () async {
      engine.meanwhile = () => Diary.current.value = _diary(hidden: true);
      await run();
      expect(engine.sent.single.works, isEmpty);
    });

    test('a friend removed during a run gets nothing', () async {
      engine.meanwhile = () => friends.emit(const FriendsState(scope: wanted));
      await run();
      expect(engine.sent.length, lessThanOrEqualTo(1));
      expect(engine.runs, 2);
    });
  });

  test('a card changed soon after the last one is due when its time comes', () {
    final now = DateTime.utc(2026, 12, 22, 12);
    final state = CardSyncState(cardHash: 'new', sent: {
      'a|one': SentCard('old', 'p', now.subtract(const Duration(hours: 1))),
      'b|one': SentCard('new', 'p', now),
      'gone|one': SentCard('old', 'p', now.subtract(const Duration(hours: 2))),
      '|one': SentCard('p', 'p', now.subtract(const Duration(hours: 2))),
    });
    expect(state.sendAgainAt(['a', 'b'], changedCardInterval, now),
        now.add(const Duration(hours: 2)));
    expect(state.sendAgainAt(['b'], changedCardInterval, now), isNull);
    // one past its time failed: not tried on and on
    expect(
        state.sendAgainAt(
            ['a'], changedCardInterval, now.add(const Duration(hours: 5))),
        isNull);
  });
}
