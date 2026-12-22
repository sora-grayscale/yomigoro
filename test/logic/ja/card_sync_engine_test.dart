import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/nostr/event.dart';
import 'package:openreads/core/nostr/keys.dart';
import 'package:openreads/core/nostr/prekeys.dart';
import 'package:openreads/core/nostr/relay.dart';
import 'package:openreads/logic/ja/card_sync_engine.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/model/reading_card.dart';

import '../../core/nostr/fake_relay.dart';

class MemoryPrekeys implements PrekeyStore {
  List<Prekey> keys = [];
  @override
  Future<List<Prekey>> load() async => keys;
  @override
  Future<void> save(List<Prekey> keys) async => this.keys = keys;
}

/// One phone: its keys, card, state and the cards it got
class Phone {
  Phone(this.name, List<String> relays, DateTime Function() clock)
      : privateKey = generatePrivateKey() {
    engine = CardSyncEngine(
      prekeys: store,
      relays: relays,
      connect: (url) => Relay(url, timeout: const Duration(seconds: 5)),
      clock: clock,
    );
  }

  final String name;
  final String privateKey;
  final store = MemoryPrekeys();
  late final CardSyncEngine engine;
  var state = const CardSyncState(enabled: true);
  final friends = <String>[];
  final received = <ReadingCard>[];
  var books = 0;
  var bigTitles = false;
  var changedAt = DateTime.utc(2026, 12, 1);

  String get publicKey => publicKeyOf(privateKey);

  final id = randomHex32().substring(0, 32);

  ReadingCard get card => ReadingCard(
        fromId: id,
        fromName: name,
        updatedAt: changedAt,
        books: [
          for (var i = 0; i < books; i++)
            CardBook.fromJson({
              't': bigTitles ? '$i ${'x' * 290}' : 'book $i',
              'a': 'someone',
              's': 'r',
            })!,
        ],
      );

  Future<void> turnOff() async {
    state = await engine.turnOff(state, identityPrivateKey: privateKey);
  }

  Future<void> sync({bool Function()? cancelled, bool atOnce = false}) async {
    final card = this.card;
    state = await engine.run(
      state,
      identityPrivateKey: privateKey,
      identityPublicKey: publicKey,
      card: card,
      cardHash: cardContentHash(card),
      friendKeys: friends,
      cancelled: cancelled,
      atOnce: atOnce,
      onCards: (cards) async => received.addAll(cards.map((e) => e.card)),
    );
  }
}

void main() {
  late FakeRelay one;
  late FakeRelay two;
  late DateTime now;
  late Phone a;
  late Phone b;

  setUp(() async {
    one = FakeRelay();
    two = FakeRelay();
    await one.start();
    await two.start();
    now = DateTime.utc(2026, 12, 9, 12);
    a = Phone('a', [one.url, two.url], () => now);
    b = Phone('b', [one.url, two.url], () => now);
    a.friends.add(b.publicKey);
    b.friends.add(a.publicKey);
  });
  tearDown(() async {
    await one.stop();
    await two.stop();
  });

  int wraps(FakeRelay relay) =>
      relay.events.where((e) => e['kind'] == 1059).length;

  test('two friends get each other\'s card in two runs each', () async {
    a.books = 2;
    b.books = 3;

    // a has no prekey of b yet, only its own is published
    await a.sync();
    expect(a.state.lastError, isNull);
    expect(wraps(one), 0);
    expect(one.events.where((e) => e['kind'] == prekeyKind).length, 1);

    // b finds a's prekey and sends its card
    await b.sync();
    expect(wraps(one), 1);
    expect(wraps(two), 1);
    expect(b.state.friendPrekeys[a.publicKey]?.publicKey,
        a.store.keys.last.publicKey);

    await a.sync();
    expect(a.received.map((e) => e.books.length), contains(3));
    await b.sync();
    expect(b.received.map((e) => e.books.length), contains(2));
  });

  test('nothing is sent again while the card is the same', () async {
    await a.sync();
    await b.sync();
    await a.sync();
    final count = one.events.length;

    now = now.add(const Duration(minutes: 1));
    await a.sync();
    await b.sync();
    expect(one.events.length, count);

    // a new card goes out, but not right after the last one
    b.books = 1;
    b.changedAt = now;
    await b.sync();
    expect(wraps(one), 2);
    now = now.add(changedCardInterval);
    await b.sync();
    expect(wraps(one), greaterThan(2));
    await a.sync();
    expect(a.received.last.books.length, 1);
  });

  test('cards are sent again before they expire', () async {
    await a.sync();
    await b.sync();
    final count = wraps(one);
    now = now.add(resendAfter);
    await b.sync();
    expect(wraps(one), count + 1);
  });

  test('a card sent to the old prekey opens after a rotation', () async {
    await a.sync();
    final first = a.store.keys.last.publicKey;
    now = now.add(prekeyRotation + const Duration(hours: 1));
    // b still has the old prekey of a, it hasn't seen the new one yet
    b.state = b.state.copyWith(friendPrekeys: {
      a.publicKey: FriendPrekey(first, 0, 1 << 40),
    });
    b.books = 4;
    await b.sync();

    await a.sync();
    expect(a.store.keys.last.publicKey, isNot(first));
    expect(a.store.keys.length, 2);
    expect(a.received.single.books.length, 4);

    // b sees the new prekey and sends to it
    final count = wraps(one);
    await b.sync();
    expect(b.state.friendPrekeys[a.publicKey]!.publicKey,
        a.store.keys.last.publicKey);
    expect(wraps(one), count + 1);
  });

  test('cards from people who aren\'t friends are left', () async {
    final c = Phone('c', [one.url, two.url], () => now);
    c.friends.add(a.publicKey);
    await a.sync();
    await c.sync();
    expect(wraps(one), 1);
    await a.sync();
    expect(a.received, isEmpty);
  });

  test('a relay that refuses is left for a while, others still work', () async {
    two.refuseAll = true;
    await a.sync();
    expect(a.state.lastError, contains('blocked'));
    expect(a.state.writeBlockedUntil.keys, [two.url]);

    await b.sync();
    expect(wraps(one), 1);
    expect(wraps(two), 0);
    await a.sync();
    expect(a.received, hasLength(1));
  });

  test('a relay that is down doesn\'t stop the run', () async {
    final down = two.url;
    await two.stop();
    await a.sync();
    expect(a.state.lastError, isNotNull);
    expect(a.state.readBlockedUntil.keys, [down]);
    await b.sync();
    await a.sync();
    expect(a.received, hasLength(1));
    // not tried again for a while
    expect(a.state.lastError, isNull);
  });

  test('a new identity starts over', () async {
    await a.sync();
    await b.sync();
    expect(b.state.sent, isNotEmpty);
    final other = Phone('b', [one.url, two.url], () => now)
      ..state = b.state
      ..friends.add(a.publicKey);
    await other.sync();
    expect(other.state.identityKey, other.publicKey);
    // sent again from the new key
    expect(wraps(one), 2);
  });

  test('the state is kept as JSON', () async {
    await a.sync();
    await b.sync();
    final again = CardSyncState.fromJson(b.state.toJson());
    expect(again.toJson(), b.state.toJson());
    expect(again.friendPrekeys[a.publicKey]?.publicKey,
        b.state.friendPrekeys[a.publicKey]?.publicKey);
  });

  test('the content hash ignores the time', () {
    final card = a.card;
    final later = ReadingCard(
      fromId: card.fromId,
      fromName: card.fromName,
      updatedAt: card.updatedAt.add(const Duration(days: 1)),
      books: card.books,
    );
    expect(cardContentHash(later), cardContentHash(card));
    a.books = 1;
    expect(cardContentHash(a.card), isNot(cardContentHash(card)));
  });

  test('a card sent before I added the friend is found', () async {
    final c = Phone('c', [one.url, two.url], () => now);
    c.friends.add(a.publicKey);
    c.books = 5;
    await a.sync();
    await c.sync();
    // not a friend yet: left, and not opened again
    await a.sync();
    expect(a.received, isEmpty);
    expect(a.state.seenWraps, isNotEmpty);

    now = now.add(const Duration(hours: 1));
    a.friends.add(c.publicKey);
    await a.sync();
    expect(a.received.single.books, hasLength(5));
    expect(a.state.fetchedFriends, contains(c.publicKey));
  });

  test('junk wraps are opened once', () async {
    await a.sync();
    final prekey = a.store.keys.last.publicKey;
    for (var i = 0; i < 5; i++) {
      one.events.add(NostrEvent.signed(
        privateKey: generatePrivateKey(),
        createdAt: unixSeconds(now),
        kind: 1059,
        tags: [
          ['p', prekey],
        ],
        content: 'junk $i',
      ).toJson());
    }
    now = now.add(const Duration(hours: 1));
    await a.sync();
    final seen = a.state.seenWraps.length;
    expect(seen, greaterThanOrEqualTo(5));
    now = now.add(const Duration(hours: 1));
    await a.sync();
    expect(a.state.seenWraps.length, seen);
  });

  test('a card too big for relays is not sent, the rest is kept', () async {
    await a.sync();
    b.books = 4000;
    b.bigTitles = true;
    await b.sync();
    expect(b.state.lastError, contains('too big'));
    expect(wraps(one), 0);
    // what was done is kept: a's prekey and the prekey sent
    expect(b.state.friendPrekeys[a.publicKey], isNotNull);
    expect(b.state.sent.keys, contains('|${one.url}'));
  });

  test('nothing is sent once cancelled', () async {
    await a.sync();
    final count = one.events.length;
    await b.sync(cancelled: () => true);
    expect(one.events.length, count);
    expect(b.state.friendPrekeys[a.publicKey], isNotNull);
  });

  test('a changed card goes at once when it is asked for', () async {
    await a.sync();
    await b.sync();
    expect(wraps(one), 1);
    b.books = 3;
    b.changedAt = now;
    now = now.add(const Duration(minutes: 1));
    await b.sync();
    expect(wraps(one), 1);
    await b.sync(atOnce: true);
    expect(wraps(one), 2);
    // the same card is not sent again, though
    await b.sync(atOnce: true);
    expect(wraps(one), 2);
  });

  test('a card changed back goes to every relay again', () async {
    await a.sync();
    await b.sync();
    expect(wraps(two), 1);
    // another card got to one relay only
    final other = b.state.sent.map((key, value) => MapEntry(
        key,
        key == '${a.publicKey}|${one.url}'
            ? SentCard('other', value.prekey, value.at)
            : value));
    b.state = b.state.copyWith(sent: other);
    now = now.add(const Duration(minutes: 10));
    b.changedAt = now;
    await b.sync();
    expect(wraps(one), 2);
    expect(wraps(two), 2);
  });

  test('changed while it was sealed, it is not sent', () async {
    await a.sync();
    var asked = 0;
    // before sending, for the friend, then before the event
    await b.sync(cancelled: () => ++asked > 2);
    expect(asked, 3);
    expect(wraps(one), 0);
    expect(wraps(two), 0);
  });

  test('turning off tells friends and deletes the prekeys', () async {
    await a.sync();
    await b.sync();
    expect(wraps(one), 1);
    now = now.add(const Duration(seconds: 10));
    await a.turnOff();
    expect(a.store.keys, isEmpty);
    expect(a.state.sent, isEmpty);

    b.books = 2;
    b.changedAt = now;
    now = now.add(changedCardInterval);
    await b.sync();
    expect(b.state.friendPrekeys[a.publicKey]!.publicKey, isEmpty);
    expect(wraps(one), 1);

    // on again: a new prekey, newer than the retraction
    now = now.add(const Duration(minutes: 1));
    await a.sync();
    await b.sync();
    expect(b.state.friendPrekeys[a.publicKey]!.publicKey,
        a.store.keys.last.publicKey);
    // a's card to b, and b's to a's new prekey
    expect(wraps(one), 3);
  });
}
