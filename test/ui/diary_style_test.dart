import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  test('the years between two viewing days', () {
    expect(diaryGapText('2026-12-03', '2019-08-10'), '7年');
    expect(diaryGapText('2026-08-10', '2019-08-10'), '7年');
    expect(diaryGapText('2026-08-09', '2019-08-10'), '6年');
    expect(diaryGapText('2020-08-10', '2019-08-10'), '1年');
    expect(diaryGapText('2020-08-09', '2019-08-10'), isNull);
  });

  test('a gap of unknown days is about, and none if it may be short', () {
    expect(diaryGapText('2019-08-10', '2001-07'), '約18年');
    expect(diaryGapText('2026', '2001'), '約25年');
    // the year may have begun a week after
    expect(diaryGapText('2020', '2019-12-25'), isNull);
    expect(diaryGapText('2021-03', '2020-02'), '約1年');
    expect(diaryGapText('2021-02', '2020-02'), isNull);
  });

  test('no gap without a date', () {
    expect(diaryGapText('', '2001-07'), isNull);
    expect(diaryGapText('2026-12-03', ''), isNull);
  });

  test('a rating is one star and a number', () {
    expect(diaryRatingText(45), '★4.5');
    expect(diaryRatingText(40), '★4');
    expect(diaryRatingText(37), '★3.7');
  });
}
