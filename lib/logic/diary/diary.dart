import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:openreads/database/database_provider.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_import.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';

/// The viewing diary (鑑賞記録), loaded with [load] and kept up to date.
/// Rows are JSON objects as in docs/media-diary.md.
class Diary {
  Diary._();

  static DiaryStore? _store;
  static DiaryStore get _db =>
      _store ??= DiaryStore(DatabaseProvider.dbProvider.db);

  @visibleForTesting
  static set store(DiaryStore store) => _store = store;

  /// Works and entries, the entries newest first
  static final current =
      ValueNotifier<DiaryFile>(const DiaryFile(<DiaryRow>[], <DiaryRow>[]));

  // a load answered late isn't shown over the one after it
  static int _loads = 0;

  static Future<void> load() async {
    final load = ++_loads;
    final file = await _db.read();
    if (load != _loads) return;
    current.value = file;
    if (!_loaded.isCompleted) _loaded.complete();
  }

  /// Whether friends are told of works, for the sheet to offer to keep one
  /// from them
  static final shared = ValueNotifier<bool>(false);

  static final _loaded = Completer<void>();

  /// Done once the diary was read, so that an empty one isn't taken for it
  static Future<void> get loaded => _loaded.future;

  static bool get isLoaded => _loaded.isCompleted;

  static final _random = Random.secure();

  /// A random UUID (version 4)
  static String newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// The time a row is written, as it's saved
  static String now() => DateTime.now().toUtc().toIso8601String();

  /// The date of today on the device, as entries have it
  static String today() {
    final day = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-'
        '${two(day.day)}';
  }

  static DiaryRow? work(String? id) {
    for (final work in current.value.works) {
      if (work['id'] == id) return work;
    }
    return null;
  }

  /// The entries of a work, newest first
  static List<DiaryRow> entriesOf(String? workId) => [
        for (final entry in current.value.entries)
          if (entry['work_id'] == workId) entry
      ];

  static DiarySummary summaryOf(String? workId) =>
      DiarySummary.of(entriesOf(workId));

  /// Adds or changes a work, an entry, or a new work with its first entry
  /// at once
  static Future<void> save({DiaryRow? work, DiaryRow? entry}) async {
    await _db.save(work: work, entry: entry);
    await load();
  }

  /// Deletes an entry, returns it to be put back with [save]
  static Future<DiaryRow?> deleteEntry(String id) async {
    DiaryRow? deleted;
    for (final entry in current.value.entries) {
      if (entry['id'] == id) deleted = entry;
    }
    await _db.deleteEntry(id);
    await load();
    return deleted;
  }

  /// Deletes a work with its entries, returns them to be put back with
  /// [restore]
  static Future<DiaryFile?> deleteWork(String id) async {
    final deleted = work(id);
    final entries = entriesOf(id);
    await _db.deleteWork(id);
    await DiaryCovers.deleteOwn(id);
    await load();
    return deleted == null ? null : DiaryFile([deleted], entries);
  }

  /// Puts back what [deleteWork] deleted
  static Future<void> restore(DiaryFile deleted) async {
    for (final work in deleted.works) {
      await _db.saveWork(work);
    }
    for (final entry in deleted.entries) {
      await _db.saveEntry(entry);
    }
    for (final work in deleted.works) {
      await DiaryCovers.restoreOwn(work['id'] as String);
    }
    await load();
  }

  /// Adds works from a file (docs/media-diary.md, 取り込み): the works and
  /// entries [mergeDiaryImport] gave, then their covers
  static Future<void> add(
      DiaryImport import, Map<String, List<int>> covers) async {
    await _db.addAll(import.works, import.entries);
    for (final entry in covers.entries) {
      await DiaryCovers.setOwn(entry.key, entry.value);
    }
    await load();
  }
}
