import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'harness.dart';

void main() {
  setUpAll(setUpUi);
  late Directory folder;
  void write(String name, String data) =>
      File('${folder.path}/$name.backup').writeAsStringSync(data);
  const book = '{"id":1,"title":"雪国","author":"川端","status":0,"has_cover":1}';
  const log = '{"book_id":1,"day":"2026-01-02","from_page":0,"to_page":20}';
  const memo = '{"book_id":1,"created":"2026-01-02","text":"雪"}';
  setUp(() {
    folder = Directory.systemTemp.createTempSync('restore-test');
    addTearDown(() => folder.deleteSync(recursive: true));
    write('books', book);
  });
  test('in-memory export validation uses the same book and record IDs', () {
    RestorePlan check(String records, String logs) => RestorePlan.parse(
          records: records,
          readingLog: logs,
          bookMemos: '[$memo]',
          readCover: (_) => null,
        );
    final plan = check(book, '[$log]');
    expect(plan.memos, hasLength(1));
    expect(plan.log, hasLength(1));
    expect(plan.missingCovers, 1);
    expect(() => check('', '[]'), throwsFormatException);
    expect(
        () => check(book, '[${log.replaceFirst('book_id":1', 'book_id":2')}]'),
        throwsFormatException);
  });
  test('old backups can omit optional records and missing covers are reported',
      () {
    final plan = RestorePlan.read(folder);
    expect(plan.books.single.hasCover, isFalse);
    expect(plan.missingCovers, 1);
    expect(plan.memos, isEmpty);
  });
  test('inconsistent records stop the whole restore', () {
    for (final row in [
      '[$log,$log]',
      '[null]',
      '{}',
      '[',
      '[${log.replaceFirst('2026-01-02', '2026-02-30')}]'
    ]) {
      write('reading_log', row);
      expect(() => RestorePlan.read(folder), throwsFormatException);
    }
    write('reading_log', '[$log]');
    for (final row in [
      '[$memo,null]',
      jsonEncode([
        {'book_id': 2, 'created': '2026-01-02', 'text': 'x'}
      ])
    ]) {
      write('book_memos', row);
      expect(() => RestorePlan.read(folder), throwsFormatException);
    }
    write('book_memos', '[$memo]');
    for (final data in ['', '$book@@@@@$book', '$book@@@@@broken']) {
      write('books', data);
      expect(() => RestorePlan.read(folder), throwsFormatException);
    }
  });
  testWidgets('review counts before replacing or cancelling', (tester) async {
    write('books',
        '$book@@@@@{"id":2,"title":"こころ","author":"漱石","status":0,"deleted":1}');
    write('book_memos', '[$memo]');
    write('reading_log', '[$log]');
    final plan = RestorePlan.read(folder);
    bool? approved;
    await pumpAt(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  approved = await plan.confirm(context);
                },
                child: const Text('open'))),
        width: 320,
        scale: 2);
    for (final label in ['キャンセル', 'バックアップを復元']) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('本棚 1冊／ゴミ箱 1冊'), findsOneWidget);
      expect(find.textContaining('読書記録 1件／読書メモ 1件'), findsOneWidget);
      expect(find.textContaining('表紙が1件'), findsOneWidget);
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(approved, label != 'キャンセル');
    }
  });
}
