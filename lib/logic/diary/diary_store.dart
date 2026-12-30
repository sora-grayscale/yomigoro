import 'dart:convert';

import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:sqflite/sqflite.dart';

const _workColumns = [
  'id',
  'kind',
  'title',
  'title_reading',
  'original_title',
  'year',
  'creators',
  'external_ids',
  'created',
  'updated',
];
const _entryColumns = [
  'id',
  'work_id',
  'type',
  'date',
  'text',
  'rating',
  'part',
  'place',
  'with_whom',
  'created',
  'updated',
];

/// A row of the file as a row of the table: fields without a column go to
/// extra, as JSON
DiaryRow _toTable(DiaryRow row, List<String> columns) {
  final extra = <String, Object?>{};
  final result = <String, Object?>{};
  row.forEach((key, value) {
    if (columns.contains(key)) {
      // an empty column is NULL, or '' for the date of an entry
      if (value != null) result[key] = value;
    } else if (value != null) {
      // even a field called extra: the column is read apart from them
      extra[key] = value;
    }
  });
  if (extra.isNotEmpty) result['extra'] = jsonEncode(extra);
  return result;
}

/// A row of the table as a row of the file, without empty fields
DiaryRow _fromTable(DiaryRow row) {
  final extra = row['extra'];
  final result = <String, Object?>{
    if (extra is String) ...(jsonDecode(extra) as Map<String, Object?>),
  };
  row.forEach((key, value) {
    if (key != 'extra' && value != null && value != '') result[key] = value;
  });
  return result;
}

DiaryRow workToTable(DiaryRow work) {
  final row = _toTable(work, _workColumns);
  final externalIds = row['external_ids'];
  if (externalIds != null) row['external_ids'] = jsonEncode(externalIds);
  return row;
}

DiaryRow workFromTable(DiaryRow row) {
  final work = _fromTable(row);
  final externalIds = work['external_ids'];
  if (externalIds is String) work['external_ids'] = jsonDecode(externalIds);
  return work;
}

DiaryRow entryToTable(DiaryRow entry) =>
    _toTable(entry, _entryColumns)..putIfAbsent('date', () => '');

DiaryRow entryFromTable(DiaryRow row) => _fromTable(row);

/// The viewing diary in the database of the app
class DiaryStore {
  DiaryStore(this._db);

  final Future<Database> _db;

  /// The whole diary, as it's written to a backup
  Future<DiaryFile> read() async {
    final db = await _db;
    return DiaryFile(
      [for (final row in await db.query('diary_work')) workFromTable(row)],
      [
        for (final row in await db.query('diary_entry',
            orderBy: 'date DESC, created DESC, id DESC'))
          entryFromTable(row)
      ],
    );
  }

  /// The diary replaced by [file] in [txn], which already holds a
  /// checked diary (DiaryFile.parse)
  static Future<void> replaceIn(Transaction txn, DiaryFile file) async {
    await txn.delete('diary_entry');
    await txn.delete('diary_work');
    final batch = txn.batch();
    for (final work in file.works) {
      batch.insert('diary_work', workToTable(work));
    }
    for (final entry in file.entries) {
      batch.insert('diary_entry', entryToTable(entry));
    }
    await batch.commit(noResult: true);
  }

  /// Adds or changes a work
  Future<void> saveWork(DiaryRow work) => save(work: work);

  /// Adds or changes an entry of a work that's saved
  Future<void> saveEntry(DiaryRow entry) => save(entry: entry);

  /// Adds or changes a work, an entry of a work, or both at once, e.g. a
  /// new movie with its first viewing: neither is saved if one can't be
  Future<void> save({DiaryRow? work, DiaryRow? entry}) async {
    final db = await _db;
    await db.transaction((txn) async {
      if (work != null) {
        validateDiary([work], const []);
        await _checkIdIsFree(txn, 'diary_entry', work['id']);
        await txn.insert('diary_work', workToTable(work),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (entry != null) {
        final works = await txn.query('diary_work',
            where: 'id = ?', whereArgs: [entry['work_id']]);
        validateDiary(works.map(workFromTable).toList(), [entry]);
        await _checkIdIsFree(txn, 'diary_work', entry['id']);
        await txn.insert('diary_entry', entryToTable(entry),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// Adds works and entries at once, e.g. from a file of works: none is
  /// saved if one can't be. A work with the ID of one there replaces it.
  Future<void> addAll(List<DiaryRow> works, List<DiaryRow> entries) async {
    final db = await _db;
    await db.transaction((txn) async {
      final had = await txn.query('diary_work');
      final byId = {for (final row in had) row['id']: workFromTable(row)};
      for (final work in works) {
        byId[work['id']] = work;
      }
      validateDiary(byId.values.toList(), entries);
      final batch = txn.batch();
      for (final work in works) {
        await _checkIdIsFree(txn, 'diary_entry', work['id']);
        batch.insert('diary_work', workToTable(work),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final entry in entries) {
        await _checkIdIsFree(txn, 'diary_work', entry['id']);
        await _checkIdIsFree(txn, 'diary_entry', entry['id']);
        batch.insert('diary_entry', entryToTable(entry));
      }
      await batch.commit(noResult: true);
    });
  }

  /// Takes back what [addAll] did, at once: [entries] and [works] go by
  /// their IDs, and [before] are works as they were
  Future<void> takeBack(Iterable<String> entries, Iterable<String> works,
      List<DiaryRow> before) async {
    final db = await _db;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in entries) {
        batch.delete('diary_entry', where: 'id = ?', whereArgs: [id]);
      }
      for (final id in works) {
        batch.delete('diary_work', where: 'id = ?', whereArgs: [id]);
      }
      for (final work in before) {
        batch.insert('diary_work', workToTable(work),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  // works and entries share their IDs: one used by both would make the
  // diary, and so every backup, invalid
  static Future<void> _checkIdIsFree(
      Transaction txn, String table, Object? id) async {
    final used = await txn.query(table, where: 'id = ?', whereArgs: [id]);
    if (used.isNotEmpty) throw DiaryError(DiaryError.duplicateId, id);
  }

  Future<void> deleteEntry(String id) async {
    final db = await _db;
    await db.delete('diary_entry', where: 'id = ?', whereArgs: [id]);
  }

  /// Deletes a work with its entries
  Future<void> deleteWork(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('diary_entry', where: 'work_id = ?', whereArgs: [id]);
      await txn.delete('diary_work', where: 'id = ?', whereArgs: [id]);
    });
  }
}
