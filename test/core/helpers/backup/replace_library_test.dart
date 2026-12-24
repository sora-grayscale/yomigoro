import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/backup/backup_import.dart';
import 'package:openreads/core/helpers/backup/staged_covers.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  File file(String name) => File(path.join(directory.path, name));
  List<String> names() => [
        for (final entry in directory.listSync()) path.basename(entry.path),
      ]..sort();

  setUp(() {
    directory = Directory.systemTemp.createTempSync('yomigoro-covers');
    file('1.jpg').writeAsStringSync('old one');
    file('2.jpg').writeAsStringSync('old two');
    file('Books.db').writeAsStringSync('db');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test('the covers of another library are gone, nothing else is', () async {
    final staged = await StagedCovers.write(
        directory, [null, Uint8List.fromList('new'.codeUnits)]);
    // the library is as it was until the books are replaced
    expect(file('1.jpg').readAsStringSync(), 'old one');
    await staged.putInPlace([1, 7]);
    expect(names(), ['7.jpg', 'Books.db']);
    expect(file('7.jpg').readAsStringSync(), 'new');
  });

  test('a restore given up leaves the covers', () async {
    final staged = await StagedCovers.write(
        directory, [Uint8List.fromList('new'.codeUnits)]);
    await staged.discard();
    expect(names(), ['1.jpg', '2.jpg', 'Books.db']);
    expect(file('1.jpg').readAsStringSync(), 'old one');
  });

  test('a backup of version 3 is read to its end or not at all', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final db = await openDatabase(path.join(directory.path, 'books.sql'));
    await db.execute('CREATE TABLE Book (id INTEGER PRIMARY KEY, '
        'item_bookTitle TEXT, item_bookAuthor TEXT, item_bookStatus TEXT, '
        'item_bookRating REAL, item_bookNumberOfPages INTEGER)');
    await db.insert('Book', {
      'item_bookTitle': 'こころ',
      'item_bookAuthor': '夏目 漱石',
      'item_bookStatus': 'read',
      'item_bookRating': 4.5,
    });
    await db
        .insert('Book', {'item_bookTitle': '門', 'item_bookStatus': 'to_read'});
    await db.close();

    final covers = <Uint8List?>[];
    final counted = <int>[];
    final books = await BackupImport.readVersion3(directory, covers,
        onBook: (count, _) => counted.add(count));
    expect(books.map((book) => book.title), ['こころ', '門']);
    expect(books.first.rating, 45);
    expect(books.last.status, BookStatus.forLater);
    expect(covers, [null, null]);
    expect(counted, [1, 2]);
  });
}
