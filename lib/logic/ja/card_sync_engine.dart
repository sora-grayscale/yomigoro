import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:openreads/core/helpers/sealed_card.dart';
import 'package:openreads/core/nostr/event.dart';
import 'package:openreads/core/nostr/gift_wrap.dart';
import 'package:openreads/core/nostr/prekeys.dart';
import 'package:openreads/core/nostr/relay.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/model/reading_card.dart';

/// The relays cards go through (#34): public ones that keep gift wraps
const cardRelays = ['wss://nos.lol', 'wss://yabu.me', 'wss://relay.damus.io'];

/// How long a card stays on relays
const wrapLifetime = Duration(days: 14);

/// A card is sent again after this, before it expires for a friend away
const resendAfter = Duration(days: 7);

/// A changed card is sent this long after the last change: many made one
/// after another go at once, and one taken back at once never goes. Nor is
/// it sent to a friend more often on its own, as relays are shared.
const changedCardInterval = Duration(minutes: 5);

/// Wraps are dated up to 2 days back, and clocks may be slow
const _fetchOverlap = Duration(days: 5);

/// Wraps asked for at a time, and at most in one run from a relay
const _page = 500;
const _maxPages = 4;

/// Wraps opened in one run, the newest first, the others next time
const _maxOpened = 500;

/// Opened wraps kept to skip, as long as a wrap can be on relays
const _maxSeen = 5000;
const _seenFor = Duration(days: 17);

/// The private prekeys, on the phone only
abstract class PrekeyStore {
  Future<List<Prekey>> load();
  Future<void> save(List<Prekey> keys);
}

/// The content of a card without its time, to tell if it changed
String cardContentHash(ReadingCard card) {
  final json = card.toJson()..remove('updatedAt');
  return sha256.convert(utf8.encode(jsonEncode(json))).toString();
}

/// Text from a relay, short and printable, as it's kept and shown
String _clean(String text) {
  final printable = text.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ');
  return printable.length > 200 ? '${printable.substring(0, 200)}…' : printable;
}

/// One exchange with the relays: gets the cards of friends and their
/// prekeys, and sends my card to the prekey of each friend. Every step is
/// done per relay, one that fails or says no doesn't stop the others.
class CardSyncEngine {
  CardSyncEngine({
    required this.prekeys,
    this.relays = cardRelays,
    Relay Function(String url)? connect,
    DateTime Function()? clock,
  })  : _connect = connect ?? ((url) => Relay(url)),
        _clock = clock ?? DateTime.now;

  final PrekeyStore prekeys;
  final List<String> relays;
  final Relay Function(String url) _connect;
  final DateTime Function() _clock;

  /// Old prekeys deleted, also while the exchange is off
  Future<void> prune() async {
    final saved = await prekeys.load();
    final pruned = prunePrekeys(saved, _clock());
    if (pruned.length != saved.length) await prekeys.save(pruned);
  }

  /// After the exchange was turned off: friends are told to stop sending,
  /// and the prekeys are deleted, cards sent to them can't be opened
  Future<CardSyncState> turnOff(
    CardSyncState state, {
    required String identityPrivateKey,
  }) async {
    final retraction = prekeyRetraction(
      identityPrivateKey: identityPrivateKey,
      now: _clock(),
    );
    await Future.wait([
      for (final url in relays)
        () async {
          final relay = _connect(url);
          try {
            await relay.connect();
            await relay.publish(retraction);
          } catch (_) {
            // the prekey expires anyway
          } finally {
            unawaited(relay.close().catchError((_) {}));
          }
        }(),
    ]);
    await prekeys.save(const []);
    return const CardSyncState().copyWith(
      cardHash: state.cardHash,
      cardChangedAt: state.cardChangedAt,
    );
  }

  /// [card] is my card, dated when its content changed, and [cardHash] its
  /// [cardContentHash]. [onCards] imports the cards of friends. Nothing is
  /// sent once [cancelled] says so. With [atOnce] a changed card doesn't wait
  /// for [changedCardInterval].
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
    final now = _clock();
    final isCancelled = cancelled ?? () => false;
    if (state.identityKey != identityPublicKey) {
      state = state.cleared().copyWith(identityKey: identityPublicKey);
    }

    // saved before it's published, a key friends use is never lost
    final saved = await prekeys.load();
    final keys = rotatePrekeys(saved, now);
    if (jsonEncode(keys) != jsonEncode(saved)) await prekeys.save(keys);
    final current = keys.last;
    final wrapKeys = {for (final key in keys) key.publicKey: key.privateKey};

    // a new friend may have sent a card before: all wraps are looked at
    final newFriend = friendKeys.any((e) => !state.fetchedFriends.contains(e));
    final seen = newFriend
        ? <String, DateTime>{}
        : ({...state.seenWraps}
          ..removeWhere((_, at) => now.difference(at) > _seenFor));
    final lastFetch = newFriend ? <String, DateTime>{} : {...state.lastFetch};

    final errors = <String>[];
    final readBlocked = {...state.readBlockedUntil}
      ..removeWhere((_, until) => !until.isAfter(now));
    final writeBlocked = {...state.writeBlockedUntil}
      ..removeWhere((_, until) => !until.isAfter(now));
    final sent = {...state.sent};
    final friendPrekeys = {
      for (final entry in state.friendPrekeys.entries)
        if (friendKeys.contains(entry.key) &&
            entry.value.expiration > unixSeconds(now))
          entry.key: entry.value,
    };

    void failed(String url, Object error, {required bool write}) {
      errors.add(error is RelayRejected
          ? '${Uri.parse(url).host}: ${_clean(error.message)}'
          : _clean('$error'));
      final Duration wait;
      if (error is RelayRejected) {
        wait = error.isFinal
            ? const Duration(hours: 6)
            : const Duration(minutes: 15);
      } else if (error is RelayException) {
        wait = const Duration(hours: 1);
      } else {
        return;
      }
      final until = now.add(wait);
      if (write || error is RelayException) writeBlocked[url] = until;
      if (!write || error is RelayException) readBlocked[url] = until;
    }

    // connect and fetch from all relays at once
    final connected = <String, Relay>{};
    final wraps = <String, NostrEvent>{};
    final friendPrekeyEvents = <NostrEvent>[];
    await Future.wait([
      for (final url in relays)
        if (!readBlocked.containsKey(url) || !writeBlocked.containsKey(url))
          () async {
            final relay = _connect(url);
            try {
              await relay.connect();
            } catch (error) {
              failed(url, error, write: false);
              return;
            }
            connected[url] = relay;
            if (readBlocked.containsKey(url)) return;
            try {
              final since = lastFetch[url]?.subtract(_fetchOverlap);
              var whole = true;
              // page by page for each key, the pages of keys differ
              for (final key in wrapKeys.keys) {
                whole &= await _fetchWraps(
                  relay,
                  {
                    'kinds': [giftWrapKind],
                    '#p': [key],
                    if (since != null) 'since': unixSeconds(since),
                  },
                  {key: wrapKeys[key]!},
                  (wrap) => wraps[wrap.id] = wrap,
                );
              }
              if (friendKeys.isNotEmpty) {
                friendPrekeyEvents.addAll(await relay.fetch({
                  'kinds': [prekeyKind],
                  'authors': friendKeys,
                  '#d': [prekeyTag],
                }));
              }
              // too many wraps: the older ones are asked for next time
              if (whole) {
                lastFetch[url] = now;
              } else {
                errors.add('${Uri.parse(url).host}: too many events');
              }
            } catch (error) {
              failed(url, error, write: false);
            }
          }(),
    ]);

    try {
      // the newest prekey of each friend, never an older one
      for (final event in friendPrekeyEvents) {
        if (!friendKeys.contains(event.pubkey)) continue;
        final stored = friendPrekeys[event.pubkey];
        if (stored != null && event.createdAt <= stored.createdAt) continue;
        final key = validPrekey(
          event,
          friendKey: event.pubkey,
          now: now,
          newestSeen: stored?.createdAt,
        );
        if (key != null) {
          friendPrekeys[event.pubkey] = FriendPrekey(
            key,
            event.createdAt,
            int.parse(event.tagValue('expiration')!),
          );
        } else if (isPrekeyRetraction(event,
            friendKey: event.pubkey, now: now)) {
          // kept as the newest, an older prekey isn't taken again
          friendPrekeys[event.pubkey] = FriendPrekey(
            '',
            event.createdAt,
            event.createdAt + prekeyLifetime.inSeconds,
          );
        }
      }

      // the cards of friends, the newest wraps first
      final fresh = wraps.values.where((e) => !seen.containsKey(e.id)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (fresh.isNotEmpty && friendKeys.isNotEmpty) {
        final collected = await compute(
          _collect,
          _CollectJob(fresh, identityPrivateKey, wrapKeys, friendKeys.toSet()),
        );
        try {
          if (collected.cards.isNotEmpty) await onCards(collected.cards);
          for (final id in collected.done) {
            seen[id] = now;
          }
        } catch (error) {
          // opened again next time
          errors.add(_clean('$error'));
        }
      }

      if (!isCancelled()) {
        await _send(
          connected: connected,
          writeBlocked: writeBlocked,
          sent: sent,
          now: now,
          myPrekey: prekeyEvent(
            identityPrivateKey: identityPrivateKey,
            prekey: current,
          ),
          card: card,
          cardHash: cardHash,
          identityPrivateKey: identityPrivateKey,
          friendKeys: friendKeys,
          friendPrekeys: friendPrekeys,
          isCancelled: isCancelled,
          atOnce: atOnce,
          failed: failed,
          errors: errors,
        );
      }
    } catch (error) {
      errors.add(_clean('$error'));
    } finally {
      for (final relay in connected.values) {
        unawaited(relay.close().catchError((_) {}));
      }
    }

    sent.removeWhere((key, _) {
      final friend = key.split('|').first;
      return friend.isNotEmpty && !friendKeys.contains(friend);
    });
    final seenList = seen.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return state.copyWith(
      lastFetch: lastFetch,
      readBlockedUntil: readBlocked,
      writeBlockedUntil: writeBlocked,
      friendPrekeys: friendPrekeys,
      sent: sent,
      seenWraps: Map.fromEntries(seenList.take(_maxSeen)),
      // a new friend counts once all wraps were fetched from a relay
      fetchedFriends: !newFriend || lastFetch.isNotEmpty
          ? List.of(friendKeys)
          : state.fetchedFriends,
      lastRun: now,
      lastError: errors.isEmpty ? null : errors.join('\n'),
      clearError: errors.isEmpty,
    );
  }

  /// The wraps for the filter, page by page from the newest, false if
  /// there were more than are taken in one run
  Future<bool> _fetchWraps(
    Relay relay,
    Map<String, dynamic> filter,
    Map<String, String> authKeys,
    void Function(NostrEvent wrap) add,
  ) async {
    int? until;
    for (var page = 0; page < _maxPages; page++) {
      final events = await relay.fetch({
        ...filter,
        'limit': _page,
        if (until != null) 'until': until,
      }, authKeys: authKeys);
      // fewer than asked for: that was all
      if (events.length < _page) {
        events.forEach(add);
        return true;
      }
      events.forEach(add);
      final oldest =
          events.map((e) => e.createdAt).reduce((a, b) => a < b ? a : b);
      // a second with more than a page can't be paged through
      if (until != null && oldest >= until) return false;
      until = oldest;
    }
    return false;
  }

  Future<void> _send({
    required Map<String, Relay> connected,
    required Map<String, DateTime> writeBlocked,
    required Map<String, SentCard> sent,
    required DateTime now,
    required NostrEvent myPrekey,
    required ReadingCard card,
    required String cardHash,
    required String identityPrivateKey,
    required List<String> friendKeys,
    required Map<String, FriendPrekey> friendPrekeys,
    required bool Function() isCancelled,
    required bool atOnce,
    required void Function(String url, Object error, {required bool write})
        failed,
    required List<String> errors,
  }) async {
    List<String> writable() => [
          for (final url in relays)
            if (connected.containsKey(url) && !writeBlocked.containsKey(url))
              url,
        ];

    final prekey = myPrekey.tagValue('prekey')!;
    for (final url in writable()) {
      final last = sent['|$url'];
      if (last != null &&
          last.prekey == prekey &&
          now.difference(last.at) < resendAfter) {
        continue;
      }
      try {
        await connected[url]!.publish(myPrekey);
        sent['|$url'] = SentCard(prekey, prekey, now);
      } catch (error) {
        failed(url, error, write: true);
      }
    }

    // a card too big for relays isn't sealed for each friend
    final json = card.encode();
    if (json.length > maxCardBytes || gzip.encode(json).length > maxCardBytes) {
      errors.add('card too big');
      return;
    }

    bool due(SentCard? last, String friendPrekey) {
      if (last == null || last.prekey != friendPrekey) return true;
      final since = now.difference(last.at);
      if (since >= resendAfter) return true;
      return (last.cardHash != cardHash ||
              // changed back to what was sent before another
              last.at.isBefore(card.updatedAt)) &&
          (atOnce || since >= changedCardInterval);
    }

    for (final friend in friendKeys) {
      if (isCancelled()) return;
      final friendPrekey = friendPrekeys[friend]?.publicKey;
      if (friendPrekey == null || friendPrekey.isEmpty) continue;
      final targets = [
        for (final url in writable())
          if (due(sent['$friend|$url'], friendPrekey)) url,
      ];
      if (targets.isEmpty) continue;

      final List<NostrEvent> events;
      try {
        events = await compute(
          _seal,
          _SealJob(card, identityPrivateKey,
              SealRecipient(friend, friendPrekey), now, now.add(wrapLifetime)),
        );
      } catch (error) {
        errors.add(_clean('$error'));
        continue;
      }
      for (final url in targets) {
        try {
          // the parts after a refused one aren't sent
          for (final event in events) {
            // what is shared was changed while it was sealed or sent
            if (isCancelled()) return;
            await connected[url]!.publish(event);
          }
          sent['$friend|$url'] = SentCard(cardHash, friendPrekey, now);
        } catch (error) {
          failed(url, error, write: true);
        }
      }
    }
  }
}

class _CollectJob {
  const _CollectJob(this.wraps, this.identity, this.wrapKeys, this.senders);
  final List<NostrEvent> wraps;
  final String identity;
  final Map<String, String> wrapKeys;
  final Set<String> senders;
}

CollectedCards _collect(_CollectJob job) => collectSealedCards(
      job.wraps,
      identityPrivateKey: job.identity,
      wrapKeys: job.wrapKeys,
      allowedSenders: job.senders,
      maxWraps: _maxOpened,
    );

class _SealJob {
  const _SealJob(
      this.card, this.privateKey, this.recipient, this.now, this.expiration);
  final ReadingCard card;
  final String privateKey;
  final SealRecipient recipient;
  final DateTime now;
  final DateTime expiration;
}

List<NostrEvent> _seal(_SealJob job) => sealCardFor(
      job.card,
      privateKey: job.privateKey,
      recipients: [job.recipient],
      now: job.now,
      expiration: job.expiration,
    );
