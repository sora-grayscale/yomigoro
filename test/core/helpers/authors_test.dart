import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/model/book.dart';

Book _book(String title, String author, {String? reading}) => Book(
      title: title,
      author: author,
      authorReading: reading,
      status: BookStatus.read,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  List<String> names(String field) =>
      authorsIn(field).map((e) => e.name).toList();
  String? main(String field) => mainAuthor(_book('', field))?.name;

  test('the people of a book, without what they did', () {
    expect(names('夏目 漱石'), ['夏目 漱石']);
    expect(names('山田鐘人 原作, アベツカサ 作画'), ['山田鐘人', 'アベツカサ']);
    expect(names('東野圭吾 著'), ['東野圭吾']);
    expect(names('東野圭吾（著）'), ['東野圭吾']);
    // their last character is of the name
    expect(names('遠藤周作'), ['遠藤周作']);
    expect(names('川端裕人／文、海老原宏美'), ['川端裕人', '文', '海老原宏美']);
    expect(names('村上春樹, 村上 春樹'), ['村上春樹']);
    expect(names('グレッグ・マキューン'), ['グレッグ・マキューン']);
    expect(names(''), isEmpty);
    expect(names(' , '), isEmpty);
  });

  test('a name turned around is one person', () {
    expect(names('Smith, John'), ['Smith, John']);
    expect(names('Neil Gaiman, Terry Pratchett'),
        ['Neil Gaiman', 'Terry Pratchett']);
  });

  test('who wrote it comes before who translated it', () {
    expect(main('村上春樹 訳, レイモンド・カーヴァー 著'), 'レイモンド・カーヴァー');
    expect(main('村上春樹 訳'), '村上春樹');
    expect(main(''), null);
  });

  test('a shelf for each author, by the reading of the names', () {
    final kokoro = _book('こころ', '夏目 漱石', reading: 'ナツメ ソウセキ');
    final botchan = _book('坊っちゃん', '夏目漱石 著');
    final kafka = _book('海辺のカフカ', '村上 春樹', reading: 'ムラカミ ハルキ');
    final akuma = _book('悪魔の手毬唄', '横溝 正史', reading: 'ヨコミゾ セイシ');
    final nobody = _book('広辞苑', '');
    final shelves = shelvesByAuthor([nobody, akuma, botchan, kafka, kokoro]);
    expect(shelves.map((e) => e.name), ['夏目漱石', '村上 春樹', '横溝 正史', '']);
    // in the order of the list
    expect(shelves.first.books, [botchan, kokoro]);
    expect(
      shelvesByAuthor([nobody, akuma, kafka], isAsc: false).map((e) => e.name),
      ['横溝 正史', '村上 春樹', ''],
    );
  });

  test('those with the most books come first when asked', () {
    final books = [
      _book('A', 'あべ'),
      _book('B', 'わだ'),
      _book('C', 'わだ'),
    ];
    expect(shelvesByAuthor(books, mostFirst: true).map((e) => e.name),
        ['わだ', 'あべ']);
  });

  test('all there is of an author, written alone or with others', () {
    expect(isBy(_book('', '夏目漱石 著'), '夏目 漱石'), isTrue);
    expect(isBy(_book('', '山田鐘人 原作, アベツカサ 作画'), 'アベツカサ'), isTrue);
    expect(isBy(_book('', '夏目 鏡子'), '夏目 漱石'), isFalse);
    expect(isBy(_book('', ''), '夏目 漱石'), isFalse);
  });
}
