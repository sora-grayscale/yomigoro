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
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';

/// The exchange of cards with friends over Nostr relays (#34), only after
/// I turned it on
class CardSyncCubit extends HydratedCubit<CardSyncState> {
  CardSyncCubit({CardSyncEngine? engine, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        _engine = engine ?? CardSyncEngine(prekeys: SecurePrekeyStore()),
        super(const CardSyncState());

  final CardSyncEngine _engine;
  final DateTime Function() _clock;

  /// Relays aren't asked for the cards of friends more often on their own
  static const interval = Duration(minutes: 5);
  static const _retry = Duration(minutes: 15);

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

  // changes of what friends see, to tell of one during a run
  int _changes = 0;

  // pages open where what friends see is being chosen
  int _held = 0;
  bool get held => _held > 0;

  /// What friends see was changed: a run under way sends nothing more of
  /// before, and the card goes [changedCardInterval] after the last change
  void cardChanged() {
    _changes++;
    _wait();
  }

  /// Nothing goes on its own while choosing, only after it is [release]d
  void hold() {
    _held++;
    emit(state.copyWith(choosing: true));
  }

  void release() {
    _held--;
    if (!held) _chosen();
  }

  void _chosen() {
    emit(state.copyWith(choosing: false));
    // not a change itself: what was asked to go at once still does
    if (state.changedAt != null) _wait();
  }

  void _wait() {
    if (state.enabled) emit(state.copyWith(changedAt: _clock()));
  }

  /// When the app starts: a choice cut short has its time again
  void started() {
    if (!held && state.choosing) _chosen();
  }

  /// When the changed card is sent, null when nothing was changed
  DateTime? get dueAt {
    final changed = state.changedAt;
    if (!state.enabled || changed == null) return null;
    final due = changed.add(changedCardInterval);
    final last = state.lastRun;
    // one that failed is tried again, but not on and on
    return last == null || last.isBefore(due) ? due : last.add(_retry);
  }

  bool get _settled {
    final changed = state.changedAt;
    return changed == null ||
        !_clock().isBefore(changed.add(changedCardInterval));
  }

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
  /// longer ago than [minInterval]. With [now] my card goes at once, as
  /// asked for, though it was just changed.
  Future<void> sync({
    required FriendsCubit friends,
    required Future<List<Book>> Function() books,
    Duration minInterval = interval,
    bool now = false,
  }) async {
    final last = state.lastRun;
    if (!state.enabled ||
        _busy ||
        friends.state.friendKeys.isEmpty ||
        (last != null && _clock().difference(last) < minInterval)) {
      return;
    }
    _busy = true;
    emit(state.copyWith(running: true));
    try {
      await _serialized(() => _run(friends, books, atOnce: now));
    } finally {
      _busy = false;
      if (state.running) emit(state.copyWith(running: false));
    }
  }

  Future<void> _run(FriendsCubit friends, Future<List<Book>> Function() books,
      {required bool atOnce}) async {
    final now = _clock();
    if (!state.enabled) return;
    try {
      final identity = await Identity.load();
      final changes = _changes;
      final shelf = await books();
      // a card without the works, while the diary isn't read yet, would
      // take them back from friends for hours: then cards are only got
      var read = true;
      if (friends.state.scope.ofDiary) {
        await Diary.loaded.timeout(diaryWait, onTimeout: () => read = false);
      }
      if (friends.state.scope.streak) {
        await ReadingLog.loaded
            .timeout(diaryWait, onTimeout: () => read = false);
      }
      // what is shared may have been changed meanwhile
      final friendsState = friends.state;
      final diary = Diary.current.value;
      final log = ReadingLog.entries.value;
      bool changed() {
        final now = friends.state;
        return _changes != changes ||
            now.myName != friendsState.myName ||
            now.scope != friendsState.scope ||
            (now.scope.ofDiary && !identical(Diary.current.value, diary)) ||
            !now.friendKeys.toSet().containsAll(friendsState.friendKeys);
      }

      final built = buildCard(
        shelf,
        diary: diary,
        log: log,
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
        atOnce: atOnce,
        cancelled: () =>
            !state.enabled ||
            !read ||
            changed() ||
            (!atOnce && (held || !_settled)),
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
        changedAt: state.changedAt,
        choosing: state.choosing,
        // sent to all, or it's tried again
        clearChanged: read &&
            !changed() &&
            (atOnce || (!held && _settled)) &&
            result.delivered(hash, friendsState.friendKeys),
        lastError: read ? null : 'local: the diary was not read',
      ));
    } catch (error) {
      emit(state.copyWith(
        lastRun: now,
        lastError: 'local: $error',
      ));
    }
  }

  @override
  CardSyncState? fromJson(Map<String, dynamic> json) =>
      CardSyncState.fromJson(json);

  @override
  Map<String, dynamic>? toJson(CardSyncState state) => state.toJson();
}
