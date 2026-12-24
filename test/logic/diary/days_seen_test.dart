import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_year.dart';

void main() {
  test('a day something was seen on keeps the days going', () {
    const diary = DiaryFile([], [
      {'type': 'viewing', 'date': '2026-12-22'},
      // no day, or nothing seen
      {'type': 'viewing', 'date': '2026-12'},
      {'type': 'viewing'},
      {'type': 'note', 'date': '2026-12-23'},
    ]);
    expect(daysSeen(diary), [DateTime(2026, 12, 22)]);
    final read = [DateTime(2026, 12, 19)];
    final today = DateTime(2026, 12, 25);
    expect(ReadingStreak(read, today).days, 0);
    expect(ReadingStreak([...read, ...daysSeen(diary)], today).days, 2);
  });
}
