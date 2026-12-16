// Run with flutter test --no-pub tool/metadata_integration.dart.
// Requires the system SQLite library (libsqlite3.so on Linux).
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/database/database_controler.dart';
import 'package:openreads/model/book.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'memory_controller.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late DatabaseController controller;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    controller = MemoryController(db);
    await db.execute('''CREATE TABLE booksTable (
      id INTEGER PRIMARY KEY, author TEXT, author_reading TEXT, deleted INTEGER,
      current_page INTEGER, publisher TEXT, book_type TEXT)''');
    await db.execute("""INSERT INTO booksTable VALUES
      (1,'山田','ヤマダ',0,42,'甲','ebook'),
      (2,'林','ハヤシ',0,10,'乙','ebook'),
      (3,'林','ハヤシ',1,18,'甲','ebook'),
      (4,'林','ハヤシ',0,21,'乙','ebook')""");
  });
  test('only selected live books change and unchanged authors keep readings',
      () async {
    final ids = {1, 2, 3};
    await controller.updateMetadata(ids, BulkEditOption.author, ' 山田 ');
    await controller.updateMetadata(ids, BulkEditOption.publisher, '丙');
    await controller.updateMetadata(ids, BulkEditOption.format, 'hardcover');
    final rows = await db.query('booksTable', orderBy: 'id');
    expect(rows.map((row) => row['author']), ['山田', '山田', '林', '林']);
    expect(
        rows.map((row) => row['author_reading']), ['ヤマダ', null, 'ハヤシ', 'ハヤシ']);
    expect(rows.map((row) => row['publisher']), ['丙', '丙', '甲', '乙']);
    expect(rows.map((row) => row['book_type']),
        ['hardcover', 'hardcover', 'ebook', 'ebook']);
    expect(rows.map((row) => row['current_page']), [42, 10, 18, 21]);
  });
  test('rejects blank input and rolls back a failed batch', () async {
    final before = await db.query('booksTable');
    await expectLater(
        controller.updateMetadata({1, 2}, BulkEditOption.author, '　 '),
        throwsArgumentError);
    await db.execute("""CREATE TRIGGER fail_update BEFORE UPDATE ON booksTable
      WHEN old.id = 2 BEGIN SELECT RAISE(ABORT,'test'); END""");
    await expectLater(
        controller.updateMetadata({1, 2}, BulkEditOption.author, '別人'),
        throwsA(isA<DatabaseException>()));
    expect(await db.query('booksTable'), before);
  });

  test('series updates preserve reading progress, volume and unrelated edits',
      () async {
    await db.execute('ALTER TABLE booksTable ADD COLUMN series_name TEXT');
    await db.execute(
        'ALTER TABLE booksTable ADD COLUMN series_volume REAL DEFAULT 2.5');
    await db.execute('ALTER TABLE booksTable ADD COLUMN date_modified TEXT');
    final books = [
      for (final id in [1, 2, 3])
        Book(
            id: id,
            title: '巻$id',
            author: '山田',
            seriesName: '新シリーズ',
            status: BookStatus.forLater,
            readings: [],
            dateAdded: DateTime(2025),
            dateModified: DateTime(2026))
    ];
    await controller.updateSeries(books, alignAuthors: false);
    final before = await db.query('booksTable', orderBy: 'id');
    expect(before.map((r) => r['series_name']), ['新シリーズ', '新シリーズ', null, null]);
    expect(before.map((r) => r['author']), ['山田', '林', '林', '林']);
    expect(before[1]['author_reading'], 'ハヤシ');
    expect(before[1]['date_modified'], DateTime(2026).toIso8601String());
    await controller.updateSeries(books, alignAuthors: true);
    final after = await db.query('booksTable', orderBy: 'id');
    expect(after.map((r) => r['author']), ['山田', '山田', '林', '林']);
    expect(after.map((r) => r['author_reading']), ['ヤマダ', null, 'ハヤシ', 'ハヤシ']);
    expect(after.map((r) => r['current_page']), [42, 10, 18, 21]);
    expect(after[1]['series_volume'], 2.5);
    expect(after[1]['publisher'], '乙');
    await db.execute("""CREATE TRIGGER fail_series BEFORE UPDATE ON booksTable
      WHEN old.id = 2 BEGIN SELECT RAISE(ABORT,'test'); END""");
    await expectLater(
        controller.updateSeries(
            [for (final b in books) b.copyWith(seriesName: '変更')],
            alignAuthors: false),
        throwsA(isA<DatabaseException>()));
    expect(await db.query('booksTable', orderBy: 'id'), after);
  });

  test('late metadata respects edits, undo and the exact edition', () async {
    final saved = Book(
        id: 10,
        isbn: '9784098501809',
        title: '葬送のフリーレン',
        author: '山田鐘人',
        status: BookStatus.forLater,
        readings: [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026));
    await db.execute('DROP TABLE booksTable');
    final columns = saved.toJSON().keys.where((key) => key != 'id').join(',');
    await db
        .execute('CREATE TABLE booksTable (id INTEGER PRIMARY KEY, $columns)');
    await controller.createBook(saved);
    final details =
        saved.copyWith(pages: 170, publisher: 'A', description: '概要');
    expect(
        await controller.fillSearchDetails(
            saved, details.copyWith(isbn: '9784098501816')),
        isFalse);
    await db.update('booksTable', {'publisher': '手入力', 'has_cover': 1});
    expect(await controller.fillSearchDetails(saved, details), isTrue);
    final row = (await db.query('booksTable')).single;
    expect(row['publisher'], '手入力');
    expect(row['pages'], 170);
    expect(row['has_cover'], 1);
    expect(await controller.undoSearchAdd(saved.copyWith()..id = 11), isFalse);
    expect(await controller.undoSearchAdd(saved), isTrue);
    expect(await controller.fillSearchDetails(saved, details), isFalse);
    expect((await db.query('booksTable')).single['deleted'], 1);
    await db.update('booksTable', {'deleted': 0, 'date_modified': 'later'});
    expect(await controller.undoSearchAdd(saved), isFalse);
    expect(await controller.fillSearchDetails(saved, details), isFalse);
  });

  test('batch undo keeps every book if one was edited', () async {
    final books = [
      for (final id in [1, 2])
        Book.empty(status: BookStatus.read)
            .copyWith(id: id, isbn: 'isbn$id', title: '第$id巻')
    ];
    await db.execute('DROP TABLE booksTable');
    final columns =
        books.first.toJSON().keys.where((key) => key != 'id').join(',');
    await db
        .execute('CREATE TABLE booksTable (id INTEGER PRIMARY KEY, $columns)');
    await controller.createBooks(books);
    await db.update('booksTable', {'current_page': 5}, where: 'id=2');
    expect(await controller.undoSearchBatch(books), isFalse);
    expect((await db.query('booksTable')).map((r) => r['deleted']), [0, 0]);
    await db.update('booksTable', {'current_page': null}, where: 'id=2');
    expect(await controller.undoSearchBatch(books), isTrue);
    expect((await db.query('booksTable')).map((r) => r['deleted']), [1, 1]);
  });

  test('batch insert returns the IDs in input order for cover assignment',
      () async {
    final books = [
      for (final title in ['第二巻', '第一巻'])
        Book(
            title: title,
            author: '作者',
            status: BookStatus.forLater,
            readings: [],
            dateAdded: DateTime(2026),
            dateModified: DateTime(2026)),
    ];
    await db.execute('DROP TABLE booksTable');
    final columns =
        books.first.toJSON().keys.where((key) => key != 'id').join(',');
    await db
        .execute('CREATE TABLE booksTable (id INTEGER PRIMARY KEY, $columns)');
    final ids = await controller.createBooks(books);
    expect(ids, hasLength(2));
    for (var i = 0; i < ids.length; i++) {
      final row =
          (await db.query('booksTable', where: 'id = ?', whereArgs: [ids[i]]))
              .single;
      expect(row['title'], books[i].title);
    }
  });
}
