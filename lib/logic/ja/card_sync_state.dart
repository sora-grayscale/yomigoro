/// What the exchange of cards over relays (#34) keeps between runs. Only
/// public things: the private prekeys are in secure storage.
class CardSyncState {
  const CardSyncState({
    this.enabled = false,
    this.cardHash,
    this.cardChangedAt,
    this.lastFetch = const {},
    this.readBlockedUntil = const {},
    this.writeBlockedUntil = const {},
    this.friendPrekeys = const {},
    this.sent = const {},
    this.identityKey,
    this.seenWraps = const {},
    this.fetchedFriends = const [],
    this.lastRun,
    this.lastError,
    this.running = false,
    this.changedAt,
    this.choosing = false,
  });

  final bool enabled;

  /// The content of my card when it last changed, and when, the time of
  /// the card sent to relays, so sending it again isn't a newer card
  final String? cardHash;
  final DateTime? cardChangedAt;

  /// By relay: the start of the last fetch that got all events
  final Map<String, DateTime> lastFetch;

  /// By relay: not asked again before, after it said no
  final Map<String, DateTime> readBlockedUntil;
  final Map<String, DateTime> writeBlockedUntil;

  /// By friend key: their newest prekey, also the floor against rollback
  final Map<String, FriendPrekey> friendPrekeys;

  /// By "friend key|relay": what was sent there last, by "|relay" my
  /// prekey
  final Map<String, SentCard> sent;

  /// My identity the records are for, they're dropped if it changed
  final String? identityKey;

  /// Ids of wraps opened before, not opened again, with when
  final Map<String, DateTime> seenWraps;

  /// The friends whose cards were looked for, cards of a new one are
  /// looked for again in all the wraps on relays
  final List<String> fetchedFriends;

  final DateTime? lastRun;

  /// What went wrong in the last run, null if all went well
  final String? lastError;

  /// When what friends see last changed, until that is sent
  final DateTime? changedAt;

  /// Whether what friends see is being chosen: kept, so that a choice cut
  /// short with the app isn't taken for made
  final bool choosing;

  /// A run is going on, not kept
  final bool running;

  CardSyncState copyWith({
    bool? enabled,
    String? cardHash,
    DateTime? cardChangedAt,
    Map<String, DateTime>? lastFetch,
    Map<String, DateTime>? readBlockedUntil,
    Map<String, DateTime>? writeBlockedUntil,
    Map<String, FriendPrekey>? friendPrekeys,
    Map<String, SentCard>? sent,
    String? identityKey,
    Map<String, DateTime>? seenWraps,
    List<String>? fetchedFriends,
    DateTime? lastRun,
    String? lastError,
    bool clearError = false,
    bool? running,
    DateTime? changedAt,
    bool clearChanged = false,
    bool? choosing,
  }) {
    return CardSyncState(
      enabled: enabled ?? this.enabled,
      cardHash: cardHash ?? this.cardHash,
      cardChangedAt: cardChangedAt ?? this.cardChangedAt,
      lastFetch: lastFetch ?? this.lastFetch,
      readBlockedUntil: readBlockedUntil ?? this.readBlockedUntil,
      writeBlockedUntil: writeBlockedUntil ?? this.writeBlockedUntil,
      friendPrekeys: friendPrekeys ?? this.friendPrekeys,
      sent: sent ?? this.sent,
      identityKey: identityKey ?? this.identityKey,
      seenWraps: seenWraps ?? this.seenWraps,
      fetchedFriends: fetchedFriends ?? this.fetchedFriends,
      lastRun: lastRun ?? this.lastRun,
      lastError: clearError ? null : lastError ?? this.lastError,
      running: running ?? this.running,
      changedAt: clearChanged ? null : changedAt ?? this.changedAt,
      choosing: choosing ?? this.choosing,
    );
  }

  /// A new start, e.g. after my key changed
  /// The time of my card stays, sending it again isn't a newer one.
  CardSyncState cleared() => CardSyncState(
        enabled: enabled,
        cardHash: cardHash,
        cardChangedAt: cardChangedAt,
        running: running,
        changedAt: changedAt,
        choosing: choosing,
      );

  /// Whether each friend who can get my card was sent the one of [hash], by
  /// any relay, since it last changed: one changed back was sent before too.
  /// While none can yet, it is when nothing went wrong.
  bool delivered(String hash, Iterable<String> friendKeys) {
    final able = friendKeys
        .where((e) => friendPrekeys[e]?.publicKey.isNotEmpty == true)
        .toList();
    if (able.isEmpty) return lastError == null && writeBlockedUntil.isEmpty;
    final got = {
      for (final entry in sent.entries)
        if (entry.value.cardHash == hash &&
            (cardChangedAt == null || !entry.value.at.isBefore(cardChangedAt!)))
          entry.key.split('|').first,
    };
    return able.every(got.contains);
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        if (cardHash != null) 'card_hash': cardHash,
        if (cardChangedAt != null) 'card_changed_at': _time(cardChangedAt!),
        'last_fetch': _times(lastFetch),
        'read_blocked_until': _times(readBlockedUntil),
        'write_blocked_until': _times(writeBlockedUntil),
        'friend_prekeys': {
          for (final e in friendPrekeys.entries) e.key: e.value.toJson(),
        },
        'sent': {for (final e in sent.entries) e.key: e.value.toJson()},
        if (identityKey != null) 'identity': identityKey,
        'seen_wraps': _times(seenWraps),
        'fetched_friends': fetchedFriends,
        if (choosing) 'choosing': true,
        if (changedAt != null) 'changed_at': _time(changedAt!),
        if (lastRun != null) 'last_run': _time(lastRun!),
        if (lastError != null) 'last_error': lastError,
      };

  static CardSyncState fromJson(Map<String, dynamic> json) {
    Map<String, T> map<T>(Object? value, T? Function(Object?) parse) {
      if (value is! Map) return const {};
      final result = <String, T>{};
      for (final entry in value.entries) {
        final parsed = parse(entry.value);
        if (entry.key is String && parsed != null) result[entry.key] = parsed;
      }
      return result;
    }

    return CardSyncState(
      enabled: json['enabled'] == true,
      cardHash: json['card_hash'] is String ? json['card_hash'] : null,
      cardChangedAt: _parse(json['card_changed_at']),
      lastFetch: map(json['last_fetch'], _parse),
      readBlockedUntil: map(json['read_blocked_until'], _parse),
      writeBlockedUntil: map(json['write_blocked_until'], _parse),
      friendPrekeys: map(json['friend_prekeys'], FriendPrekey.fromJson),
      sent: map(json['sent'], SentCard.fromJson),
      identityKey: json['identity'] is String ? json['identity'] : null,
      seenWraps: map(json['seen_wraps'], _parse),
      fetchedFriends: json['fetched_friends'] is List
          ? (json['fetched_friends'] as List).whereType<String>().toList()
          : const [],
      choosing: json['choosing'] == true,
      changedAt: _parse(json['changed_at']),
      lastRun: _parse(json['last_run']),
      lastError: json['last_error'] is String ? json['last_error'] : null,
    );
  }
}

class FriendPrekey {
  const FriendPrekey(this.publicKey, this.createdAt, this.expiration);

  /// Empty after they turned the exchange off
  final String publicKey;

  /// Seconds, as in the event
  final int createdAt;
  final int expiration;

  Map<String, dynamic> toJson() =>
      {'pub': publicKey, 'created_at': createdAt, 'expiration': expiration};

  static FriendPrekey? fromJson(Object? json) {
    if (json is! Map ||
        json['pub'] is! String ||
        json['created_at'] is! int ||
        json['expiration'] is! int) {
      return null;
    }
    return FriendPrekey(json['pub'], json['created_at'], json['expiration']);
  }
}

class SentCard {
  const SentCard(this.cardHash, this.prekey, this.at);
  final String cardHash;
  final String prekey;
  final DateTime at;

  Map<String, dynamic> toJson() =>
      {'hash': cardHash, 'prekey': prekey, 'at': _time(at)};

  static SentCard? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = _parse(json['at']);
    if (json['hash'] is! String || json['prekey'] is! String || at == null) {
      return null;
    }
    return SentCard(json['hash'], json['prekey'], at);
  }
}

String _time(DateTime time) => time.toUtc().toIso8601String();

DateTime? _parse(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

Map<String, String> _times(Map<String, DateTime> times) =>
    {for (final e in times.entries) e.key: _time(e.value)};
