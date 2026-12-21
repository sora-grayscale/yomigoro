import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_text.dart';

void main() {
  test('titles typed differently fold to the same text', () {
    expect(diaryFold('ドクター・ストレンジラブ'), diaryFold('どくたーすとれんじらぶ'));
    expect(diaryFold('千と千尋の 神隠し'), diaryFold('千と千尋の神隠し'));
    expect(diaryFold('ＰＥＲＦＥＣＴ　ＤＡＹＳ'), diaryFold('Perfect Days'));
    expect(diaryFold('ヴィム・ヴェンダース'), 'ゔぃむゔぇんだーす');
    expect(diaryFold('ｽﾀｰ・ｳｫｰｽﾞ'), diaryFold('スター・ウォーズ'));
    expect(diaryFold('ﾄﾞﾗｲﾌﾞ･ﾏｲ･ｶｰ'), diaryFold('ドライブ・マイ・カー'));
    expect(diaryFold('ﾊﾟﾌﾟﾘｶ ﾂﾞﾃﾞﾄﾞ ｳﾞ'), 'ぱぷりかづでどゔ');
    expect(diaryFold('ﾟｱﾞ'), 'ﾟあﾞ');
    expect(diaryFold('・・・'), '');
    expect(diaryFold(null), '');
    expect(diaryFold(2001), '');
  });

  test('a year is read from what a Japanese keyboard types', () {
    expect(diaryYear(''), isNull);
    expect(diaryYear('  '), isNull);
    expect(diaryYear('2001'), 2001);
    expect(diaryYear('１９９９'), 1999);
    expect(diaryYear(' 1964 '), 1964);
    expect(diaryYear('0'), invalidDiaryYear);
    expect(diaryYear('10000'), invalidDiaryYear);
    expect(diaryYear('二〇〇一'), invalidDiaryYear);
    expect(diaryYear('2001年'), invalidDiaryYear);
  });
}
