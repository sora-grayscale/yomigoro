import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';

import 'harness.dart';

const _spirited = 'a1b2c3d4-0000-4000-8000-000000000001';
const _long = 'a1b2c3d4-0000-4000-8000-000000000002';

DiaryRow _w(String id, String title) => {
      'id': id,
      'kind': 'movie',
      'title': title,
      'created': '2026-12-21T01:00:00Z',
      'updated': '2026-12-21T01:00:00Z',
    };

DiaryRow _e(int n, String work, Map<String, Object?> more) => {
      'id': 'a1b2c3d4-0000-4000-8000-${(100 + n).toString().padLeft(12, '0')}',
      'work_id': work,
      'type': 'viewing',
      'created': '2026-12-21T01:00:0${n}Z',
      'updated': '2026-12-21T01:00:0${n}Z',
      ...more,
    };

final _works = [
  _w(_spirited, '千と千尋の神隠し'),
  _w(_long, 'ドクター・ストレンジラブ または私は如何にして心配するのを止めて水爆を愛するようになったか'),
];

Book _book(int id, String title, [List<DateTime> finished = const []]) => Book(
      id: id,
      title: title,
      author: '夏目漱石',
      status: finished.isEmpty ? BookStatus.inProgress : BookStatus.read,
      readings: [for (final day in finished) Reading(finishDate: day)],
      dateAdded: DateTime(2020),
      dateModified: DateTime(2020),
    );

ReadingLogEntry _log(int book, DateTime day, int pages) =>
    ReadingLogEntry(bookId: book, day: day, fromPage: 0, toPage: pages);

void main() {
  final today = Diary.today();
  final now = DateTime.parse(today);

  setUpAll(setUpUi);

  void clear() {
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    ReadingLog.entries.value = [];
  }

  setUp(clear);
  tearDown(clear);

  Future<void> show(WidgetTester tester,
      {List<Book> books = const [],
      double width = 412,
      double scale = 1,
      int? year}) async {
    await pumpAt(
      tester,
      SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: CoversCalendar(books: books, year: year),
      ),
      width: width,
      scale: scale,
      height: 1400,
    );
    await tester.pumpAndSettle();
  }

  // the month shown is kept from one test to the next
  Future<void> leave(WidgetTester tester) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('月を選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('今月'));
    await tester.pumpAndSettle();
  }

  forEachSize('books and works fit', (tester, width, scale) async {
    Diary.current.value = DiaryFile(_works, [
      _e(1, _spirited, {'date': today}),
      _e(2, _long, {'date': today}),
      _e(3, _long, {'date': today.substring(0, 7)}),
    ]);
    ReadingLog.entries.value = [
      _log(1, now, 40),
      _log(2, now, 1200),
    ];
    await show(tester,
        books: [
          _book(1, 'こころ', [now]),
          _book(2, '世界の終りとハードボイルド・ワンダーランド'),
        ],
        width: width,
        scale: scale);
    // two works and the book finished
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('読書 1日・1,240ページ'), findsOneWidget);
    expect(find.text('鑑賞 3本'), findsOneWidget);
    expect(find.text('途中まで読んだ本'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('千と千尋の神隠し、.*こころ')));
    await tester.pumpAndSettle();
    expect(find.text('読了 · 40ページ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  testWidgets('a book read for days is on the day it was finished only',
      (tester) async {
    ReadingLog.entries.value = [
      for (var day = 1; day <= 10; day++) _log(1, DateTime(2024, 5, day), 30),
      // with no pages, on the day it was finished
      _log(2, DateTime(2024, 5, 20), 0),
    ];
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    await show(tester, books: [
      _book(1, 'こころ', [DateTime(2024, 5, 10)]),
      _book(2, '雪国', [DateTime(2024, 5, 20), DateTime(2023, 1, 1)]),
    ]);
    await tester.tap(find.byTooltip('月を選ぶ'));
    await tester.pumpAndSettle();
    // months of books are there to choose too
    expect(find.widgetWithText(ListTile, '2023年1月'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, '2024年5月'));
    await tester.pumpAndSettle();
    expect(find.byType(BookCover), findsNWidgets(2));
    expect(find.text('途中まで読んだ本'), findsNothing);
    expect(find.text('読書 11日・300ページ'), findsOneWidget);
    // a film isn't told of
    expect(find.textContaining('鑑賞'), findsNothing);
    // a day read on, without a cover, opens its pages
    await tester.tap(find.bySemanticsLabel('2024年5月3日、読書 30ページ'));
    await tester.pumpAndSettle();
    expect(find.text('こころ'), findsWidgets);
    expect(find.text('30ページ'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('films alone tell nothing of reading', (tester) async {
    Diary.current.value = DiaryFile(_works, [
      _e(1, _spirited, {'date': today, 'text': '湯気の向こう'}),
      _e(2, _spirited, {'date': '2001-07-20', 'text': '初めて'}),
    ]);
    await show(tester);
    expect(find.textContaining('読書'), findsNothing);
    expect(find.byType(DiaryCoverImage), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('千と千尋の神隠し')).first);
    await tester.pumpAndSettle();
    expect(find.text('湯気の向こう'), findsOneWidget);
    expect(find.text('初めて'), findsNothing);
    await leave(tester);
  });

  testWidgets('an empty calendar says what comes there', (tester) async {
    await show(tester);
    expect(find.textContaining('ここに並びます'), findsOneWidget);
  });

  testWidgets('a day without anything can be logged from', (tester) async {
    await show(tester);
    await tester.tap(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    final day = DateTime(now.year, now.month - 1, 5);
    await tester
        .tap(find.bySemanticsLabel(RegExp('${day.year}年${day.month}月5日、記録なし')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('この日に観た作品を記録'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<EntrySheet>(find.byType(EntrySheet)).date, diaryDay(day));
    Navigator.of(tester.element(find.byType(EntrySheet))).pop();
    await tester.pumpAndSettle();
    await leave(tester);
  });

  testWidgets('a day can be told of a book read then', (tester) async {
    final day = DateTime(now.year, now.month - 1, 5);
    final date = '${day.year}年${day.month}月5日';
    await show(tester, books: [
      _book(1, 'こころ')..readings = [Reading(startDate: DateTime(2020))],
    ]);
    await tester.tap(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('$date、記録なし')));
    await tester.pumpAndSettle();
    expect(find.text('この日に「こころ」を読んだ'), findsOneWidget);
    await leave(tester);
    // not of one begun later
    await show(tester, books: [
      _book(1, 'こころ')..readings = [Reading(startDate: now)],
    ]);
    await tester.tap(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('$date、記録なし')));
    await tester.pumpAndSettle();
    expect(find.textContaining('を読んだ'), findsNothing);
    await leave(tester);
  });

  testWidgets('days can be opened by screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    Diary.current.value = DiaryFile(_works, [
      _e(1, _spirited, {'date': today, 'text': '湯気の向こう'}),
    ]);
    await show(tester);
    final day =
        tester.getSemantics(find.bySemanticsLabel(RegExp('千と千尋の神隠し')).first);
    expect(day.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    day.owner!.performAction(day.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.text('湯気の向こう'), findsOneWidget);
    handle.dispose();
    await leave(tester);
  });

  testWidgets('nothing can be logged on a day ahead', (tester) async {
    final ahead = DateTime(now.year, now.month + 1, 5);
    Diary.current.value = DiaryFile(_works, [
      _e(1, _spirited, {'date': diaryDay(ahead)}),
    ]);
    await show(tester);
    await tester.tap(find.byTooltip('次の月'));
    await tester.pumpAndSettle();
    final date = '${ahead.year}年${ahead.month}月';
    await tester.tap(find.bySemanticsLabel(RegExp('${date}6日、記録なし')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.bySemanticsLabel(RegExp('${date}5日、千と')));
    await tester.pumpAndSettle();
    expect(find.byType(DiaryEntryItem), findsOneWidget);
    expect(find.text('この日に観た作品を記録'), findsNothing);
    await leave(tester);
  });

  testWidgets('a month long ago is two taps away, and is kept', (tester) async {
    Diary.current.value = DiaryFile(_works, [
      _e(1, _spirited, {'date': '2001-07-20'}),
    ]);
    await show(tester);
    await tester.tap(find.byTooltip('月を選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '2001年7月'));
    await tester.pumpAndSettle();
    expect(
        find.bySemanticsLabel(RegExp('2001年7月20日、千と千尋の神隠し')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await show(tester);
    expect(find.text('2001年7月'), findsOneWidget);
    // back before the first entry
    await tester.tap(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    expect(find.text('2001年6月'), findsOneWidget);
    await leave(tester);
    expect(
        tester
            .widget<IconButton>(find.ancestor(
                of: find.byIcon(Icons.chevron_right_rounded),
                matching: find.byType(IconButton)))
            .onPressed,
        isNull);
  });

  testWidgets('a year has its months only, from the last with something',
      (tester) async {
    await show(tester, year: 2024, books: [
      _book(1, 'こころ', [DateTime(2024, 5, 10)]),
      _book(2, '雪国', [DateTime(2023, 1, 1)]),
    ]);
    expect(find.text('2024年5月'), findsOneWidget);
    for (var month = 4; month >= 1; month--) {
      await tester.tap(find.byTooltip('前の月'));
      await tester.pumpAndSettle();
    }
    expect(find.text('2024年1月'), findsOneWidget);
    await tester.tap(find.byTooltip('前の月'));
    await tester.pumpAndSettle();
    expect(find.text('2024年1月'), findsOneWidget);
    await tester.tap(find.byTooltip('月を選ぶ'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '2024年5月'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '2023年1月'), findsNothing);
    expect(find.text('今月'), findsNothing);
  });
}
