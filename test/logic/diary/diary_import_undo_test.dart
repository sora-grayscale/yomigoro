import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/database/ja_columns.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_import_file.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _known = 'a1b2c3d4-0000-4000-8000-000000000001';
const _knownWork = <String, Object?>{
  'id': _known,
  'kind': 'movie',
  'title': '怪物',
  'created': '2026-12-01T00:00:00Z',
  'updated': '2026-12-01T00:00:00Z',
};

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late Directory dir;

  // one there already, whose year and poster change, and a new one
  final file = DiaryImportFile(const [
    {'kind': 'movie', 'title': '怪物', 'year': 2023, 'cover': 'a.jpg'},
    {'kind': 'movie', 'title': 'レオン', 'year': 1994, 'cover': 'b.jpg'},
  ], {
    'a.jpg': _bytes('new'),
    'b.jpg': _bytes('leon'),
  });

  Future<String?> cover(String id) async =>
      (await DiaryCovers.ownOf(id))?.file.readAsString();
  DiaryRow added() =>
      Diary.current.value.works.firstWhere((work) => work['id'] != _known);

  setUp(() async {
    sqfliteFfiInit();
    dir = await Directory.systemTemp.createTemp('yomigoro-import');
    db = await databaseFactoryFfi.openDatabase(join(dir.path, 'Books.db'),
        options: OpenDatabaseOptions(version: 1, onOpen: addJaTables));
    Diary.store = DiaryStore(Future.value(db));
    DiaryCovers.ownDirectory = Directory(join(dir.path, 'covers'));
    await Diary.save(work: _knownWork);
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
    Diary.current.value = const DiaryFile([], []);
  });

  test('undone, all is as before, an old poster too', () async {
    await DiaryCovers.setOwn(_known, _bytes('old'));
    final done = await file.apply();
    expect([done.added, done.known], [1, 1]);
    expect(Diary.current.value.entries, hasLength(2));
    expect(await cover(_known), 'new');
    final made = added()['id'] as String;
    await done.undo();
    expect(Diary.current.value.works, [_knownWork]);
    expect(Diary.current.value.entries, isEmpty);
    expect(await cover(_known), 'old');
    expect(await cover(made), isNull);
  });

  test('undone, a work without a poster has none again', () async {
    final done = await file.apply();
    await done.undo();
    expect(await cover(_known), isNull);
  });

  test('what was changed since stays', () async {
    final done = await file.apply();
    final work = {...added(), 'title': 'LEON', 'updated': Diary.now()};
    await Diary.save(work: work);
    final entry = {
      ...Diary.entriesOf(_known).single,
      'text': 'あとで書いた',
      'updated': Diary.now(),
    };
    await Diary.save(entry: entry);
    await DiaryCovers.setOwn(_known, _bytes('mine'));
    await done.undo();
    expect(added()['title'], 'LEON');
    expect(Diary.entriesOf(work['id'] as String), isEmpty);
    expect(Diary.entriesOf(_known).single['text'], 'あとで書いた');
    expect(await cover(_known), 'mine');
    expect(Diary.work(_known)!['year'], isNull);
  });
}
