import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/database/database_provider.dart';
import 'package:openreads/model/book.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// the books table of database version 9, before the Open Library IDs split
const _v9Table = 'CREATE TABLE booksTable ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, subtitle TEXT, '
    'author TEXT, publisher TEXT, description TEXT, book_type TEXT, '
    'status INTEGER, rating INTEGER, favourite INTEGER, deleted INTEGER, '
    'start_date TEXT, finish_date TEXT, pages INTEGER, '
    'publication_year INTEGER, isbn TEXT, olid TEXT, tags TEXT, '
    'my_review TEXT, notes TEXT, has_cover INTEGER, blur_hash TEXT, '
    'readings TEXT, date_added TEXT, date_modified TEXT)';

void main() {
  late Directory dir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('yomigoro-db');
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  Map<String, Object?> row(String title, String? olid) => {
        'title': title,
        'author': '',
        'status': 0,
        'favourite': 0,
        'deleted': 0,
        'has_cover': 0,
        'publication_year': 2005,
        'olid': olid,
        'readings': '',
        'date_added': '2026-12-01T00:00:00.000',
        'date_modified': '2026-12-01T00:00:00.000',
      };

  test('version 9 libraries keep their books and split Open Library IDs',
      () async {
    final path = join(dir.path, 'Books.db');
    final old = await openDatabase(
      path,
      version: 9,
      onCreate: (db, _) => db.execute(_v9Table),
    );
    await old.insert('booksTable', row('work', '/works/OL45883W'));
    await old.insert('booksTable', row('edition', 'ol7353617m'));
    await old.insert('booksTable', row('none', null));
    await old.close();

    final db = await DatabaseProvider().openAt(path);
    expect(await db.getVersion(), 10);

    final columns = (await db.rawQuery('PRAGMA table_info(booksTable)'))
        .map((e) => e['name'])
        .toSet();
    expect(
      columns,
      containsAll([
        'ol_work_id',
        'ol_edition_id',
        'original_publication_year',
        // the columns of Openreads JA are still added on open
        'title_reading',
        'series_name',
        'current_page',
        'language',
      ]),
    );

    final books = {
      for (final map in await db.query('booksTable'))
        map['title']: Book.fromJSON(map),
    };
    expect(books['work']!.olWorkId, 'OL45883W');
    expect(books['work']!.olEditionId, isNull);
    expect(books['edition']!.olEditionId, 'OL7353617M');
    expect(books['edition']!.olWorkId, isNull);
    expect(books['none']!.olWorkId, isNull);
    // the edition year isn't taken for the first published year
    expect(books['work']!.publicationYear, 2005);
    expect(books['work']!.originalPublicationYear, isNull);

    await db.close();
  });

  test('new libraries save and read both Open Library IDs', () async {
    final db = await DatabaseProvider().openAt(join(dir.path, 'New.db'));
    final id = await db.insert(
      'booksTable',
      Book(
        title: '銀河鉄道の夜',
        author: '宮沢賢治',
        status: BookStatus.forLater,
        olWorkId: 'OL1W',
        olEditionId: 'OL2M',
        language: 'jpn',
        originalPublicationYear: 1934,
        publicationYear: 1989,
        readings: [],
        dateAdded: DateTime(2026, 12, 21),
        dateModified: DateTime(2026, 12, 21),
      ).toJSON(),
    );

    final book = Book.fromJSON(
      (await db.query('booksTable', where: 'id = ?', whereArgs: [id])).single,
    );
    expect(book.olWorkId, 'OL1W');
    expect(book.olEditionId, 'OL2M');
    expect(book.language, 'jpn');
    expect(book.originalPublicationYear, 1934);
    expect(book.publicationYear, 1989);

    await db.close();
  });

  test('backups from before the split still give the Open Library IDs', () {
    final work = Book.fromJSON({
      'title': 't',
      'author': '',
      'status': 0,
      'olid': 'https://openlibrary.org/works/OL45883W/Fantastic_Mr_Fox',
    });
    expect(work.olWorkId, 'OL45883W');
    expect(work.olEditionId, isNull);
  });
}
