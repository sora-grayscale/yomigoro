import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A book scanned to be added later, e.g. at a bookshop with no signal
class InboxEntry {
  const InboxEntry(this.isbn, this.scannedAt, {this.wanted = false});

  final String isbn;
  final DateTime scannedAt;

  // scanned to be wanted (ほしい), not bought
  final bool wanted;

  Map<String, Object> toJSON() => {
        'isbn': isbn,
        'at': scannedAt.millisecondsSinceEpoch,
        if (wanted) 'wanted': true,
      };

  static InboxEntry? fromJSON(Object? json) {
    if (json is! Map) return null;
    final isbn = json['isbn'];
    final at = json['at'];
    if (isbn is! String || isbn.isEmpty || at is! int) return null;
    return InboxEntry(
      isbn,
      DateTime.fromMillisecondsSinceEpoch(at),
      wanted: json['wanted'] == true,
    );
  }
}

/// 「あとで登録」: ISBNs scanned and not added yet, kept on the phone until
/// they're added or removed. Not in backups: it's a short-lived list.
class ScanInbox {
  ScanInbox._();

  static const _key = 'scan_inbox';

  /// The books waiting, the last one scanned first
  static final entries = ValueNotifier<List<InboxEntry>>(const []);

  static Future<void>? _loading;

  // the saves are written in turn, so an older list isn't saved last
  static Future<void> _saving = Future.value();

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final String? text;
    try {
      final prefs = await SharedPreferences.getInstance();
      text = prefs.getString(_key);
    } catch (e) {
      debugPrint('the books to add later were not read: $e');
      return;
    }
    if (text == null) return;
    try {
      final list = jsonDecode(text);
      if (list is! List) return;
      entries.value = [
        for (final e in list) InboxEntry.fromJSON(e),
      ].whereType<InboxEntry>().toList();
    } on FormatException {
      // a list that can't be read is started again
    }
  }

  static bool contains(String isbn) => entries.value.any((e) => e.isbn == isbn);

  /// Keeps [isbns] that aren't kept already; returns how many were new
  static Future<int> add(
    Iterable<String> isbns, {
    bool wanted = false,
    DateTime? now,
  }) async {
    await load();
    final at = now ?? DateTime.now();
    final added = <InboxEntry>[];
    for (final isbn in isbns) {
      if (contains(isbn) || added.any((e) => e.isbn == isbn)) continue;
      added.add(InboxEntry(isbn, at, wanted: wanted));
    }
    if (added.isEmpty) return 0;
    entries.value = [...added.reversed, ...entries.value];
    await _save();
    return added.length;
  }

  /// Puts [entry] back where it was, e.g. taken off by mistake
  static Future<void> restore(InboxEntry entry, int index) async {
    await load();
    if (contains(entry.isbn)) return;
    final list = [...entries.value];
    list.insert(index.clamp(0, list.length), entry);
    entries.value = list;
    await _save();
  }

  /// Whether [isbns] are to be wanted, chosen after they were scanned
  static Future<void> setWanted(Iterable<String> isbns, bool wanted) async {
    await load();
    final changed = isbns.toSet();
    if (!entries.value
        .any((e) => changed.contains(e.isbn) && e.wanted != wanted)) {
      return;
    }
    entries.value = [
      for (final e in entries.value)
        changed.contains(e.isbn)
            ? InboxEntry(e.isbn, e.scannedAt, wanted: wanted)
            : e,
    ];
    await _save();
  }

  /// Takes [isbns] off the list, e.g. once they're added
  static Future<void> remove(Iterable<String> isbns) async {
    await load();
    final gone = isbns.toSet();
    if (!entries.value.any((e) => gone.contains(e.isbn))) return;
    entries.value = entries.value.where((e) => !gone.contains(e.isbn)).toList();
    await _save();
  }

  // the whole list is written each time, so a write that failed is made
  // up for by the next one, which isn't stopped by it
  static Future<void> _save() {
    final text = jsonEncode([for (final e in entries.value) e.toJSON()]);
    return _saving = _saving.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_key, text);
      } catch (e) {
        debugPrint('the books to add later were not saved: $e');
      }
    });
  }

  @visibleForTesting
  static void resetForTesting() {
    _loading = null;
    _saving = Future.value();
    entries.value = const [];
  }
}
