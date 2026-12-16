import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/shelf_search.dart';
import 'package:openreads/model/book.dart';

Book _book(
  String title, {
  String author = '著者',
  String? titleReading,
  String? authorReading,
  String? isbn,
  String? tags,
  String? notes,
  String? publisher,
}) =>
    Book(
      title: title,
      author: author,
      titleReading: titleReading,
      authorReading: authorReading,
      isbn: isbn,
      tags: tags,
      notes: notes,
      publisher: publisher,
      status: BookStatus.read,
      readings: [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

List<String> _titles(List<ShelfMatch> found) =>
    found.map((e) => e.book.title).toList();

void main() {
  test('title and author queries shared with the web shelf', () {
    final data =
        jsonDecode(File('core/testdata/shelf_search.json').readAsStringSync());
    final shelf = <Book>[
      for (final row in data['books'])
        _book(row['title'],
            author: row['author'],
            titleReading: row['title_reading'],
            authorReading: row['author_reading'],
            isbn: row['isbn']),
    ];
    for (final row in data['cases']) {
      expect(_titles(searchShelf(shelf, row[0])), row[1], reason: row[0]);
    }
  });

  test('an exact ISBN scan sees edited copies even after preparation',
      () async {
    final edited = _book('前', isbn: '9784062748681')..id = 724;
    await prepareShelfSearch([edited]);
    edited.isbn = '４１０－１００１５４５';
    final copy = _book('後', isbn: '9784101001548');
    expect(_titles(searchShelf([edited, copy], '4101001545')), ['前', '後']);
    expect(searchShelf([edited, copy], '9784062748681'), isEmpty);
  });

  final norwegian = _book('ノルウェイの森',
      author: '村上春樹',
      authorReading: 'ムラカミ ハルキ',
      titleReading: 'ノルウェイ ノ モリ',
      isbn: '9784062748681',
      tags: '小説|||||再読したい');
  final kafka = _book('海辺のカフカ',
      author: '村上春樹', authorReading: 'ムラカミ ハルキ', isbn: '4101001545');
  final botchan = _book('坊っちゃん',
      author: '夏目漱石', notes: '松山に行ったときに道後温泉で読み返した', publisher: '新潮社');
  final y1984 = _book('一九八四年', author: 'オーウェル', isbn: '9784151198406');
  final books = [kafka, botchan, norwegian, y1984];

  test('every word is found somewhere, the title first', () {
    expect(_titles(searchShelf(books, '村上 ノルウェイ')), ['ノルウェイの森']);
    expect(_titles(searchShelf(books, '村上')), ['ノルウェイの森', '海辺のカフカ']);
    expect(searchShelf(books, '村上 坊'), isEmpty);
  });

  test('kana, widths and the readings are folded', () {
    expect(_titles(searchShelf(books, 'むらかみ')).length, 2);
    expect(_titles(searchShelf(books, 'のるうぇい')), ['ノルウェイの森']);
    expect(_titles(searchShelf(books, '坊ちゃん')), ['坊っちゃん']);
    expect(_titles(searchShelf(books, 'ｶﾌｶ')), ['海辺のカフカ']);
  });

  test('an ISBN with or without hyphens, ISBN-10 or 13', () {
    expect(_titles(searchShelf(books, '978-4-06-274868-1')), ['ノルウェイの森']);
    // 4101001545 is 9784101001548
    expect(_titles(searchShelf(books, '9784101001548')), ['海辺のカフカ']);
    expect(_titles(searchShelf(books, '4-10-100154-5')), ['海辺のカフカ']);
    // a year isn't taken as part of an ISBN, though 9784151198406 has 1984
    expect(searchShelf(books, '1984'), isEmpty);
    expect(searchShelf(books, 'xxxxxxxxxx'), isEmpty);
  });

  test('ISBNs typed full width or with spaces, not with a wrong check digit',
      () {
    expect(_titles(searchShelf(books, '９７８４０６２７４８６８１')), ['ノルウェイの森']);
    expect(_titles(searchShelf(books, '978 4 06 274868 1')), ['ノルウェイの森']);
    expect(searchShelf(books, '4101001540'), isEmpty);
  });

  test('particles typed as spelled find readings written as they sound', () {
    final neko = _book('吾輩は猫である', titleReading: 'ワガハイ ワ ネコ デ アル');
    expect(_titles(searchShelf([neko], 'わがはいはねこ')), ['吾輩は猫である']);
  });

  test('volumes of a series in order', () {
    final found = searchShelf(
        [_book('ワンピース 10'), _book('ワンピース 2'), _book('ワンピース 1')], 'ワンピース');
    expect(_titles(found), ['ワンピース 1', 'ワンピース 2', 'ワンピース 10']);
  });

  test('a book changed in place is searched as it is now', () {
    // kept by its id
    final book = _book('こころ', tags: '小説')..id = 1;
    expect(searchShelf([book], '小説'), hasLength(1));
    book.tags = '漫画';
    expect(searchShelf([book], '小説'), isEmpty);
    expect(searchShelf([book], '漫画'), hasLength(1));
  });

  test('a snippet does not split an emoji', () {
    final book = _book('x', notes: '${'a' * 59}😀ＴＥＳＴ');
    final snippet = searchShelf([book], 'test').single.snippet!;
    expect(snippet.contains('\uD83D') && !snippet.contains('😀'), isFalse);
  });

  test('tags and the publisher', () {
    expect(_titles(searchShelf(books, '再読')), ['ノルウェイの森']);
    expect(_titles(searchShelf(books, '新潮社')), ['坊っちゃん']);
  });

  test('the notes, with where they matched', () {
    final found = searchShelf(books, '道後温泉');
    expect(_titles(found), ['坊っちゃん']);
    expect(found.single.snippet, contains('道後温泉'));
    // a book found by its title shows no part of the notes
    expect(searchShelf(books, '坊っちゃん').single.snippet, isNull);
  });

  test('the memos (読書メモ) are searched as the notes', () {
    final book = _book('こころ')..id = 42;
    final memos = {42: '先生と私\n東京の下宿'};
    final found = searchShelf([book], '先生', memos: memos);
    expect(_titles(found), ['こころ']);
    expect(found.single.snippet, '先生と私');
    expect(searchShelf([book], '下宿', memos: memos).single.snippet, '東京の下宿');
    expect(searchShelf([book], '先生'), isEmpty);
    // not across two memos
    expect(searchShelf([book], '私東京', memos: memos), isEmpty);
  });

  test('a book matching the title ranks above one matching the notes', () {
    final withNote = _book('こころ', notes: '坊っちゃんより好き');
    final found = searchShelf([withNote, botchan], '坊っちゃん');
    expect(_titles(found), ['坊っちゃん', 'こころ']);
  });

  test('nothing for nothing typed', () {
    expect(searchShelf(books, '  　'), isEmpty);
    expect(searchShelf(books, '、。'), isEmpty);
  });
}
