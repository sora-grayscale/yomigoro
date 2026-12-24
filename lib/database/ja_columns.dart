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
  // of Openreads too, which added it to its version 10 without a new number
  'language': 'TEXT',
  'classification': 'TEXT',
  'category': 'TEXT',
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

  // the viewing diary (鑑賞記録, docs/media-diary.md): fields that have no
  // column, e.g. of a later version, are kept as JSON in extra
  await db.execute('CREATE TABLE IF NOT EXISTS diary_work ('
      'id TEXT PRIMARY KEY, '
      'kind TEXT NOT NULL, '
      'title TEXT NOT NULL, '
      'title_reading TEXT, '
      'original_title TEXT, '
      'year INTEGER, '
      'creators TEXT, '
      'external_ids TEXT, '
      'created TEXT NOT NULL, '
      'updated TEXT NOT NULL, '
      'extra TEXT)');
  await db.execute('CREATE TABLE IF NOT EXISTS diary_entry ('
      'id TEXT PRIMARY KEY, '
      'work_id TEXT NOT NULL, '
      'type TEXT NOT NULL, '
      // empty without a date, so that ORDER BY date DESC puts them last
      "date TEXT NOT NULL DEFAULT '', "
      'text TEXT, '
      'rating INTEGER, '
      'part TEXT, '
      'place TEXT, '
      'with_whom TEXT, '
      'created TEXT NOT NULL, '
      'updated TEXT NOT NULL, '
      'extra TEXT)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS diary_entry_work ON diary_entry (work_id)');
  await db.execute(
      'CREATE INDEX IF NOT EXISTS diary_entry_date ON diary_entry (date)');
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
