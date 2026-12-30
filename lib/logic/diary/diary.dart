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
  /// entries [mergeDiaryImport] gave, then their covers. What is returned
  /// takes them back, but for what was changed since.
  static Future<Future<void> Function()> add(
      DiaryImport import, Map<String, List<int>> covers) async {
    final before = {for (final work in current.value.works) work['id']: work};
    // of works there already, null for one without
    final had = <String, List<int>?>{};
    for (final id in covers.keys) {
      if (before[id] == null) continue;
      had[id] = await (await DiaryCovers.ownOf(id))?.file.readAsBytes();
    }
    await _db.addAll(import.works, import.entries);
    for (final entry in covers.entries) {
      await DiaryCovers.setOwn(entry.key, entry.value);
    }
    await load();
    return () => _takeBack(import, covers, before, had);
  }

  static Future<void> _takeBack(
      DiaryImport import,
      Map<String, List<int>> covers,
      Map<Object?, DiaryRow> before,
      Map<String, List<int>?> had) async {
    // whether the cover is still the one the file had, or none
    Future<bool> covered(String id) async => listEquals(
        await (await DiaryCovers.ownOf(id))?.file.readAsBytes(), covers[id]);
    // a row saved since has another time
    final works = {for (final work in current.value.works) work['id']: work};
    final entries = {
      for (final entry in current.value.entries) entry['id']: entry,
    };
    final gone = <String>[
      for (final entry in import.entries)
        if (entries[entry['id']]?['updated'] == entry['updated'])
          entry['id'] as String,
    ];
    final goneIds = gone.toSet();
    final logged = {
      for (final entry in entries.values)
        if (!goneIds.contains(entry['id'])) entry['work_id'],
    };
    // one can be there twice, repeated in the file
    final same = {
      for (final work in import.works)
        if (works[work['id']]?['updated'] == work['updated'])
          work['id'] as String,
    };
    final made = [
      for (final id in same)
        if (before[id] == null && !logged.contains(id) && await covered(id)) id,
    ];
    await _db.takeBack(gone, made, [
      for (final id in same)
        if (before[id] != null) before[id]!,
    ]);
    for (final id in made) {
      await DiaryCovers.deleteOwn(id);
    }
    for (final id in had.keys) {
      // the work was deleted, or its cover changed since
      if (works[id] == null || !await covered(id)) continue;
      final image = had[id];
      image == null
          ? await DiaryCovers.removeOwn(id)
          : await DiaryCovers.setOwn(id, image);
    }
    await load();
  }
}
