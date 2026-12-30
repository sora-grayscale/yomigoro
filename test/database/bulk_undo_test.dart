import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/database/database_controler.dart';
import 'package:openreads/database/database_provider.dart';
import 'package:openreads/model/book.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Provider extends DatabaseProvider {
  _Provider(this.path);

  final String path;

  @override
  Future<Database> createDatabase() => openAt(path);
}

void main() {
  late DatabaseController database;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('yomigoro-bulk');
    addTearDown(() => dir.delete(recursive: true));
    database = DatabaseController(_Provider(join(dir.path, 'Books.db')));
    final db = await database.dbClient.db;
    addTearDown(db.close);
  });

  Future<int> add(String author, String reading) => database.createBook(Book(
        title: 'こころ',
        author: author,
        authorReading: reading,
        publisher: '新潮社',
        status: BookStatus.read,
        readings: const [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026),
      ));

  test('authors changed at once come back with their readings', () async {
    final ids = {
      await add('夏目漱石', 'ナツメソウセキ'),
      await add('森鴎外', 'モリオウガイ'),
      await add('太宰治', 'ダザイオサム'),
    };
    final before = await database.getBulkFields(ids);
    await database.updateMetadata(ids, BulkEditOption.author, '太宰治');
    final after = await database.getBulkFields(ids);

    // changed since: another author, and what the change was not about
    final last = (await database.getBook(ids.elementAt(1)))!;
    await database.updateBook(last.copyWith(author: '芥川龍之介'));
    final first = (await database.getBook(ids.first))!;
    await database.updateBook(first.copyWith(publisher: '岩波書店', rating: 40));

    await database.restoreBulkFields(before, after);
    final books = [for (final id in ids) (await database.getBook(id))!];
    expect(books.map((e) => e.author), ['夏目漱石', '芥川龍之介', '太宰治']);
    expect(books.first.authorReading, 'ナツメソウセキ');
    expect(books.last.authorReading, 'ダザイオサム');
    expect(books.first.publisher, '岩波書店');
    expect(books.first.rating, 40);
  });

  test('a series books were grouped into is taken back', () async {
    final id = await add('夏目漱石', 'ナツメソウセキ');
    final book = (await database.getBook(id))!;
    final before = await database.getBulkFields({id});
    await database.updateSeries([
      book.copyWith(
          author: '漱石', seriesName: '全集', dateModified: DateTime(2027))
    ], alignAuthors: true);
    final after = await database.getBulkFields({id});
    expect(after.single['series_name'], '全集');
    await database.restoreBulkFields(before, after);
    expect(await database.getBulkFields({id}), before);
  });
}
