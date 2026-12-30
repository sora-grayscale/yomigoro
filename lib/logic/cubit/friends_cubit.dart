import 'dart:io';
import 'dart:math';

import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/reading_card.dart';

/// A friend whose reading card I have
class Friend {
  const Friend({
    required this.friendId,
    required this.cardId,
    required this.name,
    required this.updatedAt,
    required this.bookCount,
    this.pubkey,
  });

  /// The id on this phone
  final String friendId;

  /// The id on the friend's cards
  final String cardId;
  final String name;
  final DateTime updatedAt;
  final int bookCount;

  /// The friend's key, once cards are signed (#33)
  final String? pubkey;

  Map<String, dynamic> toJson() => {
        'friend_id': friendId,
        'card_id': cardId,
        'name': name,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'book_count': bookCount,
        if (pubkey != null) 'pubkey': pubkey,
      };

  static Friend? fromJson(Object? json) {
    if (json is! Map) return null;
    final updatedAt = DateTime.tryParse('${json['updated_at']}');
    if (json['friend_id'] is! String ||
        json['card_id'] is! String ||
        updatedAt == null) {
      return null;
    }
    return Friend(
      friendId: json['friend_id'],
      cardId: json['card_id'],
      name: json['name'] is String ? json['name'] : '?',
      updatedAt: updatedAt,
      bookCount: json['book_count'] is int ? json['book_count'] : 0,
      pubkey: json['pubkey'] is String ? json['pubkey'] : null,
    );
  }
}

class FriendsState {
  const FriendsState({
    this.myId = '',
    this.myName = '',
    this.myPublicKey,
    this.scope = const ShareScope(),
    this.lastSharedAt,
    this.sharedFinishedCount = 0,
    this.friends = const [],
    this.hidden = const {},
    this.seen,
    this.cards = const {},
  });

  /// The id on my cards
  final String myId;
  final String myName;

  /// My key when friends were last given it, to tell when it changed
  final String? myPublicKey;
  final ShareScope scope;
  final DateTime? lastSharedAt;

  /// How many times I had finished books when I last sent my card
  final int sharedFinishedCount;
  final List<Friend> friends;

  /// Recommendations I'm not interested in
  final Set<String> hidden;

  /// The keys of the events of friends that were on the screen, null until
  /// they are kept
  final Set<String>? seen;

  /// The events not seen yet
  Set<String> news(Iterable<FriendEvent> events) => seen == null
      ? const {}
      : {for (final event in events) event.key}.difference(seen!);

  /// The cards of the friends by the friend id, kept in files
  final Map<String, ReadingCard> cards;

  List<FriendCard> get friendCards => [
        for (final friend in friends)
          if (cards[friend.friendId] != null)
            FriendCard(
                friendId: friend.friendId, card: cards[friend.friendId]!),
      ];

  Friend? friendWithKey(String publicKey) {
    for (final friend in friends) {
      if (friend.pubkey == publicKey) return friend;
    }
    return null;
  }

  /// The friend with the key and the id, a key is never of two friends
  Friend? friendWithKeyAndCardId(String publicKey, String cardId) {
    for (final friend in friends) {
      if (friend.pubkey == publicKey && friend.cardId == cardId) {
        return friend;
      }
    }
    return null;
  }

  /// The keys of the friends who can get a sealed card
  List<String> get friendKeys =>
      friends.map((e) => e.pubkey).whereType<String>().toSet().toList();

  Friend? friendWithCardId(String cardId) {
    for (final friend in friends) {
      if (friend.cardId == cardId) return friend;
    }
    return null;
  }

  FriendsState copyWith({
    String? myId,
    String? myName,
    String? myPublicKey,
    ShareScope? scope,
    DateTime? lastSharedAt,
    int? sharedFinishedCount,
    List<Friend>? friends,
    Set<String>? hidden,
    Set<String>? seen,
    Map<String, ReadingCard>? cards,
  }) {
    return FriendsState(
      myId: myId ?? this.myId,
      myName: myName ?? this.myName,
      myPublicKey: myPublicKey ?? this.myPublicKey,
      scope: scope ?? this.scope,
      lastSharedAt: lastSharedAt ?? this.lastSharedAt,
      sharedFinishedCount: sharedFinishedCount ?? this.sharedFinishedCount,
      friends: friends ?? this.friends,
      hidden: hidden ?? this.hidden,
      seen: seen ?? this.seen,
      cards: cards ?? this.cards,
    );
  }
}

/// Why a card of a friend isn't imported
enum CardImportProblem {
  /// My own card
  own,

  /// From the future, it would keep the real ones out
  future,

  /// Signed by a key of no friend
  unknownKey,

  /// Signed by a friend, but with the id of another one
  wrongId,

  /// Not signed, from a friend whose key I have
  needsSeal,

  /// Not newer than the card I have
  older,
}

/// null if the card can be imported. [sender] is the key that signed it,
/// null for a plain card.
CardImportProblem? checkCardImport(
  FriendsState state,
  ReadingCard card, {
  String? sender,
  required DateTime now,
}) {
  if (card.fromId == state.myId) return CardImportProblem.own;
  if (card.updatedAt.isAfter(now.add(const Duration(days: 1)))) {
    return CardImportProblem.future;
  }

  final existing = state.friendWithCardId(card.fromId);
  if (sender != null) {
    // signed: only from a friend added with their QR code, with their id
    if (state.friendWithKeyAndCardId(sender, card.fromId) == null) {
      return state.friendWithKey(sender) == null
          ? CardImportProblem.unknownKey
          : CardImportProblem.wrongId;
    }
  } else if (existing?.pubkey != null) {
    // not back to plain cards once the keys were exchanged
    return CardImportProblem.needsSeal;
  }

  if (existing != null) {
    // the same card again if the file of it was lost
    final lost = state.cards[existing.friendId] == null;
    final older = lost
        ? card.updatedAt.isBefore(existing.updatedAt)
        : !card.updatedAt.isAfter(existing.updatedAt);
    if (older) return CardImportProblem.older;
  }
  return null;
}

/// My reading card and the cards of my friends (#32)
class FriendsCubit extends HydratedCubit<FriendsState> {
  FriendsCubit() : super(const FriendsState()) {
    if (state.myId.isEmpty) emit(state.copyWith(myId: randomId()));
    Diary.shared.value = state.scope.works;
    _loadCards();
  }

  /// 16 random bytes in hex
  static String randomId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256))
        .map((e) => e.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Directory get _directory =>
      Directory('${appDocumentsDirectory.path}/friends');

  File _cardFile(String friendId) => File('${_directory.path}/$friendId.json');

  Future<void> _loadCards() async {
    final cards = <String, ReadingCard>{};
    for (final friend in state.friends) {
      try {
        final file = _cardFile(friend.friendId);
        if (!await file.exists()) continue;
        cards[friend.friendId] = ReadingCard.decode(await file.readAsBytes());
      } catch (_) {
        // a broken file, the friend can send the card again
      }
    }
    if (isClosed) return;
    // a card imported meanwhile is newer
    emit(state.copyWith(
      cards: {...cards, ...state.cards},
      // nothing that was there before it was kept is news
      seen: state.seen ??
          _keys(friendEvents([
            for (final e in cards.entries)
              FriendCard(friendId: e.key, card: e.value)
          ], DateTime.now())),
    ));
  }

  void setMyName(String name) => emit(state.copyWith(myName: name.trim()));

  /// Keeps my key, true if it isn't the one friends had, e.g. after the
  /// app was restored from a backup without it
  bool keyChanged(String publicKey) {
    final known = state.myPublicKey;
    if (known == publicKey) return false;
    emit(state.copyWith(myPublicKey: publicKey));
    return known != null && state.friendKeys.isNotEmpty;
  }

  void setScope(ShareScope scope) {
    emit(state.copyWith(scope: scope));
    Diary.shared.value = scope.works;
  }

  void markShared(DateTime now, int finishedCount) => emit(state.copyWith(
        lastSharedAt: now,
        sharedFinishedCount: finishedCount,
      ));

  // imports from a file and from relays (#34) one at a time
  Future<void> _importing = Future.value();

  /// Keeps the card as the latest one of the friend, false if a newer one
  /// came meanwhile
  Future<bool> importCard(ReadingCard card) {
    final result = _importing.then((_) => _importCard(card));
    _importing = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<bool> _importCard(ReadingCard card) async {
    final existing = state.friendWithCardId(card.fromId);
    if (existing != null &&
        state.cards[existing.friendId] != null &&
        !card.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }
    final friendId = existing?.friendId ?? randomId();

    await _directory.create(recursive: true);
    final file = _cardFile(friendId);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(card.encode(), flush: true);
    await temp.rename(file.path);

    final friend = Friend(
      friendId: friendId,
      cardId: card.fromId,
      name: card.fromName,
      updatedAt: card.updatedAt,
      bookCount: card.books.length,
      pubkey: existing?.pubkey,
    );
    emit(state.copyWith(
      friends: [
        for (final e in state.friends)
          if (e.friendId != friendId) e,
        friend,
      ],
      cards: {...state.cards, friendId: card},
    ));
    return true;
  }

  /// Keeps the key of a friend from their QR code (#33). A friend
  /// without a card yet waits for one.
  void addFriendKey({
    required String cardId,
    required String publicKey,
    required String name,
  }) {
    final existing = state.friendWithCardId(cardId);
    final friend = Friend(
      friendId: existing?.friendId ?? randomId(),
      cardId: cardId,
      name: existing?.name ?? name,
      updatedAt: existing?.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      bookCount: existing?.bookCount ?? 0,
      pubkey: publicKey,
    );
    emit(state.copyWith(friends: [
      for (final e in state.friends)
        if (e.friendId != friend.friendId) e,
      friend,
    ]));
  }

  Future<void> removeFriend(String friendId) async {
    emit(state.copyWith(
      friends: state.friends.where((e) => e.friendId != friendId).toList(),
      cards: {...state.cards}..remove(friendId),
    ));
    try {
      await _cardFile(friendId).delete();
    } catch (_) {}
  }

  static Set<String> _keys(Iterable<FriendEvent> events) =>
      {for (final event in events) event.key};

  /// [events], all there are, are on the screen
  void see(Iterable<FriendEvent> events) =>
      emit(state.copyWith(seen: _keys(events)));

  void hide(Iterable<String> keys) =>
      emit(state.copyWith(hidden: {...state.hidden, ...keys}));

  void unhide(Iterable<String> keys) =>
      emit(state.copyWith(hidden: {...state.hidden}..removeAll(keys)));

  @override
  FriendsState? fromJson(Map<String, dynamic> json) {
    final scope = json['scope'];
    final friends = json['friends'];
    final hidden = json['hidden'];
    final seen = json['seen'];
    return FriendsState(
      myId: json['my_id'] is String ? json['my_id'] : '',
      myName: json['my_name'] is String ? json['my_name'] : '',
      myPublicKey:
          json['my_public_key'] is String ? json['my_public_key'] : null,
      scope: scope is Map
          ? ShareScope(
              toRead: scope['to_read'] == true,
              unfinished: scope['unfinished'] == true,
              wanted: scope['wanted'] == true,
              seenWorks: scope['seen_works'] == true,
              wantedWorks: scope['wanted_works'] == true,
              streak: scope['streak'] == true,
            )
          : const ShareScope(),
      lastSharedAt: json['last_shared_at'] is String
          ? DateTime.tryParse(json['last_shared_at'])
          : null,
      sharedFinishedCount: json['shared_finished_count'] is int
          ? json['shared_finished_count']
          : 0,
      friends: friends is List
          ? friends.map(Friend.fromJson).whereType<Friend>().toList()
          : const [],
      hidden: hidden is List ? hidden.whereType<String>().toSet() : const {},
      seen: seen is List ? seen.whereType<String>().toSet() : null,
    );
  }

  @override
  Map<String, dynamic>? toJson(FriendsState state) => {
        'my_id': state.myId,
        'my_name': state.myName,
        if (state.myPublicKey != null) 'my_public_key': state.myPublicKey,
        'scope': {
          'to_read': state.scope.toRead,
          'unfinished': state.scope.unfinished,
          'wanted': state.scope.wanted,
          'seen_works': state.scope.seenWorks,
          'wanted_works': state.scope.wantedWorks,
          'streak': state.scope.streak,
        },
        if (state.lastSharedAt != null)
          'last_shared_at': state.lastSharedAt!.toUtc().toIso8601String(),
        'shared_finished_count': state.sharedFinishedCount,
        'friends': [for (final friend in state.friends) friend.toJson()],
        'hidden': state.hidden.toList(),
        if (state.seen != null) 'seen': state.seen!.toList(),
      };
}
