import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:openreads/database/ja_columns.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _work = 'a1b2c3d4-0000-4000-8000-000000000001';
const _other = 'a1b2c3d4-0000-4000-8000-000000000009';

DiaryRow _w(String id, [Map<String, Object?> more = const {}]) => {
      'id': id,
      'kind': 'movie',
      'title': '千と千尋の神隠し',
      'created': '2026-12-21T01:00:00Z',
      'updated': '2026-12-21T01:00:00Z',
      ...more,
    };

DiaryRow _e(String id, [Map<String, Object?> more = const {}]) => {
      'id': id,
      'work_id': _work,
      'type': 'viewing',
      'created': '2026-12-21T01:00:00Z',
      'updated': '2026-12-21T01:00:00Z',
      ...more,
    };

String _id(int n) => 'a1b2c3d4-0000-4000-8000-${n.toString().padLeft(12, '0')}';

// a diary with every field, fields of a later version and an undated entry
final _file = DiaryFile([
  _w(_work, {
    'title_reading': 'せんとちひろのかみかくし',
    'original_title': 'Spirited Away',
    'year': 2001,
    'creators': '宮崎駿',
    'external_ids': {'wikidata': 'Q155653'},
    'poster': {'width': 300},
  }),
  _w(_other, {'kind': 'play', 'title': '夏の夜の夢'}),
], [
  _e(_id(2), {
    'date': '2026-12-20',
    'text': '湯屋の場面で泣いた',
    'rating': 45,
    'part': '後半',
    'place': '映画館',
    'with_whom': '家族',
    'seat': 'J-12',
  }),
  _e(_id(3), {'type': 'note', 'date': '2026-12', 'text': '思い出した'}),
  _e(_id(4)),
  _e(_id(5), {'type': 'wish', 'work_id': _other}),
]);

Map<Object?, DiaryRow> _byId(List<DiaryRow> rows) =>
    {for (final row in rows) row['id']: row};

void main() {
  late Database db;
  late DiaryStore store;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('yomigoro-diary');
    addTearDown(() => dir.delete(recursive: true));
    db = await openDatabase(join(dir.path, 'Books.db'),
        version: 1, onOpen: addJaTables);
    addTearDown(() => db.close());
    store = DiaryStore(Future.value(db));
  });

  Future<void> replace(DiaryFile file) =>
      db.transaction((txn) => DiaryStore.replaceIn(txn, file));

  test('a diary comes out of the database as it went in', () async {
    // through the text of a backup, as a restore does
    await replace(DiaryFile.parse(_file.toText()));
    final read = await store.read();

    expect(_byId(read.works), _byId(_file.works));
    expect(_byId(read.entries), _byId(_file.entries));
    expect(() => DiaryFile.parse(read.toText()), returnsNormally);
  });

  test('entries are read newest first with undated ones last', () async {
    await replace(_file);
    final read = await store.read();

    expect(read.entries.map((e) => e['id']),
        diaryTimeline(_file.entries).map((e) => e['id']));
  });

  test('a restored diary replaces the one there was', () async {
    await replace(_file);
    await replace(DiaryFile([_w(_other)], const []));
    final read = await store.read();

    expect(read.works.map((w) => w['id']), [_other]);
    expect(read.entries, isEmpty);
  });

  test('entries are saved only for works that are there', () async {
    await store.saveWork(_w(_work));
    await store.saveEntry(_e(_id(2), {'text': '良かった'}));
    // saving it again changes it
    await store.saveEntry(_e(_id(2), {'text': 'やっぱり良かった'}));

    await expectLater(
      store.saveEntry(_e(_id(3), {'work_id': _other})),
      throwsA(isA<DiaryError>()
          .having((e) => e.code, 'code', DiaryError.unknownWork)),
    );
    await expectLater(
      store.saveEntry(_e(_id(4), {'type': 'note'})),
      throwsA(isA<DiaryError>()
          .having((e) => e.code, 'code', DiaryError.emptyEntry)),
    );
    await expectLater(
      store.saveWork(_w(_other, {'title': ' '})),
      throwsA(isA<DiaryError>()),
    );

    final read = await store.read();
    expect(read.works, hasLength(1));
    expect(read.entries.single['text'], 'やっぱり良かった');
  });

  test('a new work and its first entry are saved together or not at all',
      () async {
    await expectLater(
      store.save(work: _w(_work), entry: _e(_id(2), {'rating': 99})),
      throwsA(isA<DiaryError>()),
    );
    expect((await store.read()).works, isEmpty);

    await store.save(work: _w(_work), entry: _e(_id(2)));
    expect((await store.read()).entries, hasLength(1));
  });

  test('deleting a work deletes its entries only', () async {
    await replace(_file);
    await store.deleteWork(_work);
    final read = await store.read();

    expect(read.works.map((w) => w['id']), [_other]);
    expect(read.entries.map((e) => e['id']), [_id(5)]);
  });

  test('null fields and a field called extra come back as they were', () async {
    final file = DiaryFile([
      _w(_work, {'year': null, 'extra': 'a later field'}),
    ], [
      _e(_id(2), {'date': null, 'text': null}),
    ]);
    await replace(DiaryFile.parse(file.toText()));
    final read = await store.read();

    expect(read.works.single['extra'], 'a later field');
    expect(read.works.single.containsKey('year'), isFalse);
    expect(read.entries.single.containsKey('date'), isFalse);
    expect(DiarySummary.of(read.entries).times, 1);
  });

  test('only the cover of a work is changed, as the work is now', () async {
    const one = '0b8f3c52-6a1d-4e57-9c3b-2f4d5e6a7b8c';
    const two = '1b8f3c52-6a1d-4e57-9c3b-2f4d5e6a7b8c';
    const now = '2026-12-22T00:00:00Z';
    await replace(_file);
    DiaryRow without(DiaryRow row) => {...row}
      ..remove('cover')
      ..remove('updated');
    Future<DiaryRow> read() async => _byId((await store.read()).works)[_work]!;

    expect(await store.setCover(_work, one, now), '');
    expect((await read())['cover'], one);
    expect(without(await read()), without(_file.works.first));
    expect((await store.read()).entries, hasLength(_file.entries.length));
    expect(await store.setCover(_work, two, now), one);
    // an undo of the first isn't over the second
    expect(await store.setCover(_work, '', now, expected: one), isNull);
    expect((await read())['cover'], two);
    expect(await store.setCover(_work, '', now, expected: two), two);
    expect((await read()).containsKey('cover'), isFalse);
    // a work deleted meanwhile doesn't come back
    await store.deleteWork(_work);
    expect(await store.setCover(_work, one, now), isNull);
    expect((await store.read()).works, hasLength(1));
  });

  test('a work and an entry can\'t have the same ID', () async {
    await store.saveWork(_w(_work));
    await store.saveEntry(_e(_id(2)));

    await expectLater(
      store.saveWork(_w(_id(2))),
      throwsA(isA<DiaryError>()
          .having((e) => e.code, 'code', DiaryError.duplicateId)),
    );
    await expectLater(
      store.saveEntry(_e(_work)),
      throwsA(isA<DiaryError>()
          .having((e) => e.code, 'code', DiaryError.duplicateId)),
    );
    final text = (await store.read()).toText();
    expect(() => DiaryFile.parse(text), returnsNormally);
  });

  group('RestorePlan', () {
    final book = jsonEncode({
      'id': 1,
      'title': '銀河鉄道の夜',
      'author': '宮沢賢治',
      'status': 1,
    });
    RestorePlan plan(String? diary) => RestorePlan.parse(
          records: book,
          readingLog: null,
          bookMemos: null,
          diary: diary,
          readCover: (_) => null,
        );

    test('reads the diary of a backup', () {
      final diary = plan(_file.toText()).diary!;
      expect(diary.works, hasLength(2));
      expect(diary.entries, hasLength(4));
    });

    test('keeps the diary of the app for a backup without one', () {
      expect(plan(null).diary, isNull);
    });

    test('a backup of only a diary can be restored, of nothing can\'t', () {
      RestorePlan noBooks(String? diary) => RestorePlan.parse(
            records: '',
            readingLog: null,
            bookMemos: null,
            diary: diary,
            readCover: (_) => null,
          );

      expect(noBooks(_file.toText()).books, isEmpty);
      expect(() => noBooks(null), throwsFormatException);
      expect(() => noBooks('{"version":1,"works":[],"entries":[]}'),
          throwsFormatException);
    });

    test('stops at a broken diary', () {
      final broken = jsonDecode(_file.toText()) as Map<String, Object?>;
      (broken['entries'] as List).add(_e(_id(6), {'date': '2026-02-30'}));
      expect(() => plan(jsonEncode(broken)), throwsA(isA<DiaryError>()));
      expect(() => plan('{"version":2,"works":[],"entries":[]}'),
          throwsA(isA<DiaryError>()));
    });
  });
}
