import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/search_text.dart';

void main() {
  test('folds titles like Unicode NFKC does', () {
    // every title, reading and creator in the recorded NDL Search answers,
    // folded with Python's unicodedata
    final pairs = jsonDecode(
      File('test/fixtures/ndl_search/fold_parity.json').readAsStringSync(),
    ) as List;
    final different = [
      for (final pair in pairs)
        if (foldTitle(pair[0] as String) != pair[1])
          '${pair[0]}: ${foldTitle(pair[0] as String)} != ${pair[1]}',
    ];
    expect(different, isEmpty);
  });

  test('folds widths, kana, old kanji and punctuation', () {
    expect(foldTitle('５２ヘルツのクジラたち'), '52ヘルツノクジラタチ');
    expect(foldTitle('ﾊﾘｰ･ﾎﾟｯﾀｰ'), 'ハリーポッター');
    expect(foldTitle('推し、燃ゆ'), foldTitle('推し燃ゆ'));
    expect(foldTitle('齋藤孝'), foldTitle('斎藤孝'));
    expect(foldTitle('Re: ゼロ'), 're' 'ゼロ');
  });

  test('っ before ちゃ after a kanji is written or not', () {
    expect(foldTitle('坊っちゃん'), foldTitle('坊ちゃん'));
    // elsewhere it tells words apart
    expect(foldTitle('待って'), isNot(foldTitle('待て')));
    expect(foldTitle('三ッ谷'), isNot(foldTitle('三谷')));
    expect(foldTitle('ハッチャク'), 'ハッチャク');
  });

  test('sokuonVariant writes っ before ちゃ the other way', () {
    expect(sokuonVariant('坊ちゃん'), '坊っちゃん');
    expect(sokuonVariant('坊っちゃん'), '坊ちゃん');
    expect(sokuonVariant('こころ'), isNull);
    // no nonsense spellings to search for
    expect(sokuonVariant('出会って5秒でバトル'), isNull);
    expect(sokuonVariant('引越し'), isNull);
  });

  test('folds Roman numeral characters to letters', () {
    expect(foldWidth('ファイナルファンタジーⅦ'), 'ファイナルファンタジーVII');
    expect(foldWidth('ⅻ'), 'xii');
    expect(SearchQuery.parse('ドラゴンクエスト Ⅺ').volume, 11);
  });

  test('readings are compared as they sound', () {
    // NDL Search writes the particle は as ワ
    expect(foldReading('キミタチ ワ ドウ イキルカ'), foldReading('きみたちはどういきるか'));
    expect(foldReading('チンモク ノ ハル'), foldReading('ちんもくのはる'));
  });

  group('SearchQuery', () {
    test('splits off a volume after a space', () {
      for (final q in [
        '葬送のフリーレン 13',
        '葬送のフリーレン 13巻',
        '葬送のフリーレン　１３',
        '葬送のフリーレン 第13巻',
        '葬送のフリーレン XIII'
      ]) {
        final query = SearchQuery.parse(q);
        expect(query.core, '葬送のフリーレン', reason: q);
        expect(query.volume, 13, reason: q);
      }
    });

    test('splits off a volume glued with 巻', () {
      final query = SearchQuery.parse('薬屋のひとりごと3巻');
      expect(query.core, '薬屋のひとりごと');
      expect(query.volume, 3);
    });

    test('keeps numbers that are part of the title', () {
      for (final q in ['アポロ13', '1Q84', '思い出の1984', 'カフネ 2024']) {
        final query = SearchQuery.parse(q);
        expect(query.volume, null, reason: q);
        expect(query.core, foldWidth(q), reason: q);
      }
    });

    test('上 中 下', () {
      final query = SearchQuery.parse('ノルウェイの森 下');
      expect(query.core, 'ノルウェイの森');
      expect(query.volumeLabel, '下');
    });

    test('a single roman letter is not a volume', () {
      expect(SearchQuery.parse('Malcolm X').volume, null);
    });
  });

  test('similarity', () {
    expect(similarity('ノルウェイノモリ', 'ノルウェイノモリ'), 1);
    expect(similarity('カガミノコジョウ', 'カガミノコジヨウ'), closeTo(7 / 8, 0.01));
    expect(similarity('', 'x'), 0);
  });

  test('particles as they sound', () {
    expect(spokenKana('よるはみじかしあるけよおとめ'), 'よるわみじかしあるけよおとめ');
    expect(spokenKana('せかいのおわりをさがして'), 'せかいのおわりおさがして');
    expect(spokenKana('きみへ'), 'きみえ');
    // は starting a word, in a word, or two of them: not told apart
    expect(spokenKana('はるのうた'), null);
    expect(spokenKana('わがはいはねこである'), null);
    expect(spokenKana('へいせいのうた'), null);
    expect(spokenKana('はっぱはみどり'), 'はっぱわみどり');
    expect(spokenKana('夜は短し'), null);
  });

  test('fragments of a title', () {
    expect(searchFragments('成瀬は天下を取りに行く'), '成瀬 天下');
    expect(searchFragments('ノルウェーの森'), 'ノルウェ の森');
    expect(searchFragments('カフネ'), null);
  });
}
