import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

import 'harness.dart';

final _book = Book(
  id: 1,
  title: 'こころ',
  author: '夏目漱石',
  status: BookStatus.inProgress,
  readings: [],
  pages: 378,
  currentPage: 96,
  dateAdded: DateTime(2026),
  dateModified: DateTime(2026),
);

void main() {
  setUpAll(setUpUi);

  // read so many days before today
  void read(Iterable<int> ago) {
    final now = DateTime.now();
    ReadingLog.entries.value = [
      for (final days in ago)
        ReadingLogEntry(
          bookId: 1,
          day: DateTime(now.year, now.month, now.day - days),
          fromPage: 0,
          toPage: 10,
        ),
    ];
  }

  tearDown(() => ReadingLog.entries.value = const []);

  Future<void> pump(WidgetTester tester,
          {double width = 360, double scale = 1, ThemeData? theme}) =>
      pumpAt(tester, SingleChildScrollView(child: StreakCard(books: [_book])),
          width: width, scale: scale, theme: theme);

  forEachSize('the streak, its weeks and the page of today',
      (tester, width, scale) async {
    read([for (var i = 1; i < 130; i++) i]);
    await pump(tester, width: width, scale: scale);
    expect(find.bySemanticsLabel(RegExp('129日つづいています')), findsWidgets);
    await tester.tap(find.byType(StreakCard));
    await tester.pumpAndSettle();
    expect(find.text('いちばん長くて129日'), findsOneWidget);
    expect(find.textContaining('2日まで空いても'), findsOneWidget);
    await tester.ensureVisible(find.text('今日のページを記録'));
    await tester.tap(find.text('今日のページを記録'));
    await tester.pumpAndSettle();
    expect(find.text('96'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read today, nothing is asked for', (tester) async {
    read([0, 2, 5]);
    for (final theme in themes.values) {
      await pump(tester, theme: theme);
      expect(find.bySemanticsLabel(RegExp('3日つづいています')), findsWidgets);
    }
    await tester.tap(find.byType(StreakCard));
    await tester.pumpAndSettle();
    expect(find.byType(StreakSheet), findsOneWidget);
    expect(find.text('今日のページを記録'), findsNothing);
  });

  testWidgets('after a break, the days read are told and not a zero',
      (tester) async {
    read([5, 6, 7, 20]);
    await pump(tester);
    expect(
        find.bySemanticsLabel(RegExp('この30日のうち4日、読んだり観たりしました')), findsWidgets);
    // nothing at all for a month
    read([40]);
    await tester.pumpAndSettle();
    expect(find.byType(InkWell), findsNothing);
  });
}
