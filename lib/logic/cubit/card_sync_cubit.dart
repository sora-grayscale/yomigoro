import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/ja/card_sync_engine.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/logic/ja/identity.dart';
import 'package:openreads/logic/ja/prekey_store.dart';
import 'package:openreads/model/book.dart';

/// The exchange of cards with friends over Nostr relays (#34), only after
/// I turned it on
class CardSyncCubit extends HydratedCubit<CardSyncState> {
  CardSyncCubit({CardSyncEngine? engine})
      : _engine = engine ?? CardSyncEngine(prekeys: SecurePrekeyStore()),
        super(const CardSyncState());

  final CardSyncEngine _engine;

  /// Relays aren't asked more often on their own
  static const interval = Duration(minutes: 15);

  /// How long a run waits for the diary to be read
  @visibleForTesting
  static Duration diaryWait = const Duration(seconds: 30);

  // runs, turning off and pruning one at a time: they save prekeys
  Future<void> _queue = Future.value();
  var _busy = false;

  Future<void> _serialized(Future<void> Function() job) {
    final result = _queue.then((_) => job());
    _queue = result.catchError((_) {});
    return result;
  }

  int _shelf = 0;

  /// A run under way sends no card of the books before, e.g. one made
  /// private since
  void booksChanged() => _shelf++;

  void setEnabled(bool enabled) {
    if (enabled == state.enabled) return;
    emit(state.copyWith(enabled: enabled));
    if (!enabled) _serialized(_turnOff);
  }

  Future<void> _turnOff() async {
    // turned on again meanwhile
    if (state.enabled) return;
    try {
      final identity = await Identity.load();
      final off = await _engine.turnOff(
        state,
        identityPrivateKey: identity.privateKey,
      );
      if (!state.enabled) emit(off);
    } catch (_) {
      // the prekeys go with the next pruning
    }
  }

  /// Old prekeys deleted, also when the exchange is off
  Future<void> prune() => _serialized(() async {
        try {
          await _engine.prune();
        } catch (_) {}
      });

  /// A run if it's on, there are friends with keys, and the last run was
  /// longer ago than [minInterval]
  Future<void> sync({
    required FriendsCubit friends,
    required Future<List<Book>> Function() books,
    Duration minInterval = interval,
  }) async {
    final last = state.lastRun;
    if (!state.enabled ||
        _busy ||
        friends.state.friendKeys.isEmpty ||
        (last != null && DateTime.now().difference(last) < minInterval)) {
      return;
    }
    _busy = true;
    emit(state.copyWith(running: true));
    try {
      // again when what is shared was changed during it, a few times
      var again = true;
      for (var i = 0; i < 3 && again; i++) {
        await _serialized(() async => again = await _run(friends, books));
      }
    } finally {
      _busy = false;
      if (state.running) emit(state.copyWith(running: false));
    }
  }

  /// True when nothing more was sent as what is shared was changed
  Future<bool> _run(
      FriendsCubit friends, Future<List<Book>> Function() books) async {
    final now = DateTime.now();
    if (!state.enabled) return false;
    try {
      final identity = await Identity.load();
      final shelfThen = _shelf;
      final shelf = await books();
      // a card without the works, while the diary isn't read yet, would
      // take them back from friends for hours: then cards are only got
      var read = true;
      if (friends.state.scope.works) {
        await Diary.loaded.timeout(diaryWait, onTimeout: () => read = false);
      }
      // what is shared may have been changed meanwhile
      final friendsState = friends.state;
      final diary = Diary.current.value;
      bool changed() {
        final now = friends.state;
        return _shelf != shelfThen ||
            now.scope != friendsState.scope ||
            (now.scope.works && !identical(Diary.current.value, diary)) ||
            !now.friendKeys.toSet().containsAll(friendsState.friendKeys);
      }

      final built = buildCard(
        shelf,
        diary: diary,
        scope: friendsState.scope,
        id: friendsState.myId,
        name: friendsState.myName,
        now: now,
      );
      final hash = cardContentHash(built);
      final changedAt = hash == state.cardHash && state.cardChangedAt != null
          ? state.cardChangedAt!
          : now;
      // kept before the run, the time stays the same if it fails
      if (read) emit(state.copyWith(cardHash: hash, cardChangedAt: changedAt));

      final result = await _engine.run(
        state,
        identityPrivateKey: identity.privateKey,
        identityPublicKey: identity.publicKey,
        card: built.at(changedAt),
        cardHash: hash,
        friendKeys: friendsState.friendKeys,
        cancelled: () => !state.enabled || !read || changed(),
        onCards: (cards) async {
          for (final opened in cards) {
            final problem = checkCardImport(
              friends.state,
              opened.card,
              sender: opened.sender,
              now: DateTime.now(),
            );
            if (problem == null) await friends.importCard(opened.card);
          }
        },
      );
      // turned off meanwhile: the records are cleared after this
      emit(result.copyWith(
        enabled: state.enabled,
        lastError: read ? null : 'local: the diary was not read',
      ));
      return state.enabled && read && changed();
    } catch (error) {
      emit(state.copyWith(
        lastRun: now,
        lastError: 'local: $error',
      ));
      return false;
    }
  }

  @override
  CardSyncState? fromJson(Map<String, dynamic> json) =>
      CardSyncState.fromJson(json);

  @override
  Map<String, dynamic>? toJson(CardSyncState state) => state.toJson();
}
