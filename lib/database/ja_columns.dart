import 'package:sqflite/sqflite.dart';

/// Columns that only Openreads JA has. They are added when the database is
/// opened instead of with a new database version, so a later version of
/// Openreads can still use its own version numbers.
const jaBookColumns = {
  'title_reading': 'TEXT',
  'author_reading': 'TEXT',
  'label': 'TEXT',
  'publication_date': 'TEXT',
  'series_name': 'TEXT',
  'series_volume': 'REAL',
  'current_page': 'INTEGER',
  'pinned': 'INTEGER DEFAULT 0',
};

/// Tables that only Openreads JA has, made when the database is opened
Future<void> addJaTables(Database db) async {
  // the pages read each day, one row a book a day
  await db.execute('CREATE TABLE IF NOT EXISTS reading_log ('
      'book_id INTEGER NOT NULL, '
      'day TEXT NOT NULL, '
      'from_page INTEGER NOT NULL, '
      'to_page INTEGER NOT NULL, '
      'PRIMARY KEY (book_id, day))');

  // notes on books, at a page or not
  await db.execute('CREATE TABLE IF NOT EXISTS book_memo ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'book_id INTEGER NOT NULL, '
      'page INTEGER, '
      'text TEXT NOT NULL, '
      'created TEXT NOT NULL)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS book_memo_book ON book_memo (book_id)');
}

Future<void> addJaBookColumns(Database db) async {
  final columns = await db.rawQuery('PRAGMA table_info(booksTable)');
  final existing = columns.map((e) => e['name']).toSet();

  for (final column in jaBookColumns.entries) {
    if (existing.contains(column.key)) continue;
    await db.execute(
      'ALTER TABLE booksTable ADD COLUMN ${column.key} ${column.value}',
    );
  }
}
