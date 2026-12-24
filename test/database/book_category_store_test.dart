import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_category.dart';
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
    final dir = await Directory.systemTemp.createTemp('yomigoro-category');
    addTearDown(() => dir.delete(recursive: true));
    database = DatabaseController(_Provider(join(dir.path, 'Books.db')));
    final db = await database.dbClient.db;
    addTearDown(db.close);
  });

  Future<Book> add({String? tags}) async {
    final id = await database.createBook(Book(
      title: 'こころ',
      author: '夏目漱石',
      isbn: '9784101010014',
      tags: tags,
      status: BookStatus.read,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    ));
    return (await database.getBook(id))!;
  }

  test('codes that came while a book was open stay when it is saved', () async {
    final open = await add();
    await database
        .setClassifications([open.copyWith(classification: 'ndc:913.6')]);
    await database.updateBook(open.copyWith(favourite: true));
    var saved = (await database.getBook(open.id!))!;
    expect(saved.favourite, isTrue);
    expect(saved.classification, 'ndc:913.6');

    // but not on another edition
    final other = open.copyWith()..isbn = '9784003101018';
    await database.updateBook(other);
    saved = (await database.getBook(open.id!))!;
    expect(saved.classification, null);

    // nor do late ones of the edition before
    await database
        .setClassifications([open.copyWith(classification: 'ndc:913.6')]);
    expect((await database.getBook(open.id!))!.classification, null);
  });

  test('a category takes no tag away that came meanwhile', () async {
    final open = await add(tags: 'SF');
    await database.updateBook(
        open.copyWith(tags: tagsWith(open, privateTag, added: true)));
    final now = DateTime(2026, 12, 24);
    final manga = await database
        .updateCategories([open.id!, 999], BookCategory.manga, now);
    expect(tagsOf(manga.single), ['SF', privateTag, mangaTag]);
    final back = await database.updateCategories([open.id!], null, now);
    expect(tagsOf(back.single), ['SF', privateTag]);
    final saved = (await database.getBook(open.id!))!;
    expect(tagsOf(saved), ['SF', privateTag]);
    expect(saved.category, null);
    expect(saved.dateModified, now);
  });
}
