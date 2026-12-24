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
        directory, [1, 7], [null, Uint8List.fromList('new'.codeUnits)]);
    // the library is as it was until the books are replaced
    expect(file('1.jpg').readAsStringSync(), 'old one');
    await staged.putInPlace();
    expect(names(), ['7.jpg', 'Books.db']);
    expect(file('7.jpg').readAsStringSync(), 'new');
  });

  test('a restore given up leaves the covers', () async {
    final staged = await StagedCovers.write(
        directory, [5], [Uint8List.fromList('new'.codeUnits)]);
    await staged.discard();
    expect(names(), ['1.jpg', '2.jpg', 'Books.db']);
    expect(file('1.jpg').readAsStringSync(), 'old one');
  });

  test('closed in the middle, the covers are put in place at the next start',
      () async {
    Uint8List cover(String text) => Uint8List.fromList(text.codeUnits);
    await StagedCovers.write(
        directory, [1, 2, 3], [cover('a'), null, cover('b')]);
    final folder = path.join(directory.path, 'restored_covers');
    File(path.join(folder, 'books.json.part'))
        .renameSync(path.join(folder, 'books.json'));
    // the first was put in place already
    File(path.join(folder, '0.jpg')).renameSync(file('1.jpg').path);

    await StagedCovers.finish(directory);
    expect(names(), ['1.jpg', '3.jpg', 'Books.db']);
    expect(file('1.jpg').readAsStringSync(), 'a');
    expect(file('3.jpg').readAsStringSync(), 'b');
  });

  test('closed before the books were replaced, nothing changes', () async {
    await StagedCovers.write(directory, [
      1
    ], [
      Uint8List.fromList([1])
    ]);
    await StagedCovers.finish(directory);
    expect(names(), ['1.jpg', '2.jpg', 'Books.db']);
    expect(file('1.jpg').readAsStringSync(), 'old one');
  });

  test('the goals of version 3 without the years that are none', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    expect(await BackupImport.readChallengesVersion3(directory), isNull);
    final db = await openDatabase(path.join(directory.path, 'years.sql'));
    await db.execute('CREATE TABLE Year (id INTEGER PRIMARY KEY, '
        'item_year TEXT, item_challenge_books INTEGER, '
        'item_challenge_pages INTEGER)');
    await db.insert('Year', {'item_year': '2021', 'item_challenge_books': 12});
    await db.insert('Year', {'item_year': 'x'});
    await db.insert('Year', {'item_challenge_books': 3});
    await db.close();
    final goals = await BackupImport.readChallengesVersion3(directory);
    expect(goals, isNot(contains('|||||')));
    expect(goals, contains('2021'));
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
