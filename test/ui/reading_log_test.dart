import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/ui/statistics_screen/reading_log_screen.dart';

import 'package:openreads/ui/statistics_screen/widgets/stats_header.dart';

import 'harness.dart';

const _film = 'a1b2c3d4-0000-4000-8000-000000000001';

DiaryRow _seen(int n, String? date) => {
      'id': 'a1b2c3d4-0000-4000-8000-${(100 + n).toString().padLeft(12, '0')}',
      'work_id': _film,
      'type': 'viewing',
      if (date != null) 'date': date,
      'text': '木漏れ日$n',
      'created': '2026-12-21T01:00:0${n}Z',
      'updated': '2026-12-21T01:00:0${n}Z',
    };

final _books = [
  Book(
    id: 1,
    title: 'こころ',
    author: '夏目漱石',
    status: BookStatus.read,
    rating: 45,
    myReview: '先生の手紙を一気に読んだ。',
    readings: [
      Reading(
          startDate: DateTime(2026, 11, 3), finishDate: DateTime(2026, 12, 21)),
    ],
    dateAdded: DateTime(2020),
    dateModified: DateTime(2020),
  ),
  Book(
    id: 2,
    title: '世界の終りとハードボイルド・ワンダーランド',
    author: '村上春樹',
    status: BookStatus.inProgress,
    readings: const [],
    dateAdded: DateTime(2020),
    dateModified: DateTime(2020),
  ),
];

class _Shelf extends Fake implements BookCubit {
  @override
  List<Book>? get allBooksNow => _books;
  @override
  Stream<List<Book>> get allBooks => Stream.value(_books);
}

void main() {
  setUpAll(setUpUi);

  setUp(() {
    bookCubit = _Shelf();
    ReadingLog.entries.value = [
      ReadingLogEntry(
          bookId: 1, day: DateTime(2026, 12, 21), fromPage: 300, toPage: 378),
      ReadingLogEntry(
          bookId: 2, day: DateTime(2026, 12, 20), fromPage: 97, toPage: 120),
      ReadingLogEntry(
          bookId: 9, day: DateTime(2026, 12, 19), fromPage: 0, toPage: 5),
    ];
    Diary.current.value = DiaryFile([
      {
        'id': _film,
        'kind': 'movie',
        'title': 'PERFECT DAYS',
        'created': '2026-12-21T01:00:00Z',
        'updated': '2026-12-21T01:00:00Z',
      }
    ], [
      _seen(1, '2026-12-21'),
      _seen(2, '2026-12'),
      _seen(3, null),
    ]);
  });

  tearDown(() {
    ReadingLog.entries.value = const [];
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
  });

  forEachSize('the log fits', (tester, width, scale) async {
    await pumpAt(tester, ReadingLogScreen(books: _books),
        width: width, scale: scale, height: 4000);
    expect(find.text('2026年12月'), findsOneWidget);
    expect(find.text('読書 3日・106ページ'), findsOneWidget);
    expect(find.text('鑑賞 2本'), findsOneWidget);
    expect(find.text('読了 ★4.5'), findsOneWidget);
    expect(find.text('先生の手紙を一気に読んだ。'), findsOneWidget);
    expect(find.text('+23ページ'), findsOneWidget);
    expect(find.text('削除した本'), findsOneWidget);
    // one day is told once, for the film and the book
    expect(find.text('21'), findsOneWidget);
    // begun in the month before
    expect(find.text('読み始め'), findsOneWidget);
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('木漏れ日1'), lessThan(y('+23ページ')));
    expect(y('+23ページ'), lessThan(y('木漏れ日2')));
    expect(y('木漏れ日2'), lessThan(y('2026年11月')));
    expect(y('2026年11月'), lessThan(y('木漏れ日3')));
  });

  testWidgets('books or works alone', (tester) async {
    await pumpAt(tester, ReadingLogScreen(books: _books),
        width: 360, scale: 1, height: 3000);
    await tester.tap(find.text('本'));
    await tester.pumpAndSettle();
    expect(find.text('木漏れ日1'), findsNothing);
    expect(find.text('鑑賞 2本'), findsNothing);
    expect(find.text('読了 ★4.5'), findsOneWidget);
    await tester.tap(find.text('鑑賞'));
    await tester.pumpAndSettle();
    expect(find.text('木漏れ日1'), findsOneWidget);
    expect(find.text('読了 ★4.5'), findsNothing);
  });

  testWidgets('what is chosen stays above the log, and is swiped between',
      (tester) async {
    await pumpAt(tester, ReadingLogScreen(books: _books),
        width: 360, scale: 1, height: 480);
    final header = tester.getRect(find.byType(StatsHeader));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(StatsHeader)), header);
    for (final of in [StatsOf.books, StatsOf.seen]) {
      await tester.fling(
          find.byType(CustomScrollView), const Offset(-250, 0), 1000);
      await tester.pumpAndSettle();
      expect(tester.widget<StatsHeader>(find.byType(StatsHeader)).of, of);
    }
    expect(find.text('鑑賞ログ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last days, and the way to all', (tester) async {
    await pumpAt(tester, SingleChildScrollView(child: LatestLog(books: _books)),
        width: 360, scale: 1, height: 1400);
    expect(find.text('削除した本'), findsOneWidget);
    // neither a month alone nor the day before the last three
    expect(find.text('木漏れ日2'), findsNothing);
    expect(find.text('読み始め'), findsNothing);
    await tester.tap(find.text('読書ログ'));
    await tester.pumpAndSettle();
    expect(find.byType(ReadingLogScreen), findsOneWidget);
    expect(find.text('木漏れ日3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works of no day alone have the way to the log too',
      (tester) async {
    ReadingLog.entries.value = const [];
    Diary.current.value =
        DiaryFile(Diary.current.value.works, [_seen(2, '2026-12')]);
    await pumpAt(tester, const LatestLog(books: []), width: 360, scale: 1);
    expect(find.text('木漏れ日2'), findsNothing);
    expect(find.text('読書ログ'), findsOneWidget);
  });

  testWidgets('works alone chosen, the books are found again without any',
      (tester) async {
    await pumpAt(tester, ReadingLogScreen(books: _books),
        width: 360, scale: 1, height: 3000);
    await tester.tap(find.text('鑑賞'));
    await tester.pumpAndSettle();
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    await tester.pumpAndSettle();
    expect(find.text('読了 ★4.5'), findsOneWidget);
  });

  testWidgets('the year chosen before goes along, and all are a press away',
      (tester) async {
    await pumpAt(
        tester, ReadingLogScreen(books: _books, of: StatsOf.seen, year: 2026),
        width: 360, scale: 1, height: 3000);
    expect(find.text('読了 ★4.5'), findsNothing);
    expect(find.text('2026'), findsOneWidget);
    await tester.tap(find.byTooltip('表示する年'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全期間').last);
    await tester.pumpAndSettle();
    expect(find.text('全期間'), findsOneWidget);
  });

  testWidgets('a year has its own, and nothing is no log', (tester) async {
    await pumpAt(tester, LatestLog(books: _books, year: 2025),
        width: 360, scale: 1);
    expect(find.text('読書ログ'), findsNothing);
  });

  forEachSize('the first record of a day', (tester, width, scale) async {
    final now = DateTime(2026, 12, 24);
    for (final days in [1, 57, 100]) {
      await pumpAt(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width - 62,
            child: ReadingMoment(
              streak: ReadingStreak(
                  [for (var i = 0; i < days; i++) DateTime(2026, 12, 24 - i)],
                  now),
              pages: 12,
              left: 180,
              finish: '1月2日',
            ),
          ),
        ),
        width: width,
        scale: scale,
      );
      await tester.pumpAndSettle();
      expect(find.text('+12ページ'), findsOneWidget);
      expect(find.text('$days日目'), days == 1 ? findsNothing : findsOneWidget);
      expect(find.text('残り180ページ\nこのペースなら1月2日ごろ読了'), findsOneWidget);
    }
  });
}
