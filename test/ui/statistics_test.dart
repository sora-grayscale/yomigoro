import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/bloc/stats_bloc/stats_bloc.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/ui/common/segments.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';
import 'package:openreads/ui/statistics_screen/widgets/seen_year.dart';
import 'package:openreads/ui/statistics_screen/widgets/statistics.dart';
import 'package:openreads/ui/statistics_screen/widgets/stats_header.dart';
import 'package:openreads/ui/statistics_screen/widgets/widgets.dart';

import 'harness.dart';

final _now = DateTime.now();

Book _book(int id, String title, DateTime? finished,
        {int days = 5,
        int? pages = 320,
        int? rating = 45,
        BookFormat format = BookFormat.paperback,
        BookStatus status = BookStatus.read}) =>
    Book(
      id: id,
      title: title,
      author: id.isEven ? '村上 春樹' : 'ガブリエル・ガルシア゠マルケス',
      publisher: '新潮社',
      status: status,
      rating: rating,
      pages: pages,
      bookFormat: format,
      tags: '小説',
      readings: [
        if (finished != null)
          Reading(
            startDate: finished.subtract(Duration(days: days)),
            finishDate: finished,
          ),
      ],
      dateAdded: DateTime(2020),
      dateModified: DateTime(2020),
    );

final _books = [
  _book(1, '世界の終りとハードボイルド・ワンダーランド', DateTime(_now.year, 1, 9), pages: 1248),
  _book(2, '雪国', DateTime(_now.year, 1, 20), days: 0, pages: 96),
  _book(3, '百年の孤独', DateTime(_now.year, 1, 25),
      days: 200, format: BookFormat.ebook),
  _book(4, 'こころ', DateTime(_now.year - 1, 11, 3), format: BookFormat.hardcover),
  _book(5, '海辺のカフカ', DateTime(_now.year - 1, 12, 3),
      format: BookFormat.audiobook),
  _book(6, '罪と罰', null, status: BookStatus.forLater),
  _book(7, '銀河鉄道の夜', null, status: BookStatus.inProgress),
  _book(8, '城', null, status: BookStatus.unfinished),
];

Future<StatsLoaded> _load(WidgetTester tester, List<Book> books) async {
  final state = await tester.runAsync(() async {
    final bloc = StatsBloc()..add(StatsLoad(books));
    final state = await bloc.stream.firstWhere((e) => e is StatsLoaded);
    await bloc.close();
    return state;
  });
  return state! as StatsLoaded;
}

Future<void> _pump(
  WidgetTester tester,
  StatsLoaded state, {
  double width = 412,
  double scale = 1,
  double height = 5200,
  ThemeData? theme,
  int? booksGoal,
}) async {
  final challenge = ChallengeBloc();
  addTearDown(challenge.close);
  if (booksGoal != null) {
    await tester.runAsync(() async {
      challenge.add(ChangeChallengeEvent(
          books: booksGoal, pages: 12000, year: _now.year));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
  }
  await pumpAt(
    tester,
    BlocProvider.value(
      value: challenge,
      child: Statistics(
          state: state, books: _books, setChallenge: (_, __, ___) {}),
    ),
    width: width,
    scale: scale,
    height: height,
    theme: theme,
  );
  await tester.pumpAndSettle();
}

Future<void> _openYear(WidgetTester tester, String year) async {
  await tester.tap(find.byTooltip('表示する年'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(year).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpUi);

  setUp(() {
    Statistics.details.value = true;
    ReadingLog.entries.value = [
      for (var i = 0; i < 5; i++)
        ReadingLogEntry(
          bookId: 1,
          day: DateTime(_now.year, _now.month, _now.day - i),
          fromPage: 0,
          toPage: 12 + i * 40,
        ),
    ];
  });

  forEachSize('all years, with a goal', (tester, width, scale) async {
    final state = await _load(tester, _books);
    await _pump(tester, state, width: width, scale: scale, booksGoal: 40);
    expect(find.byType(MonthChart), findsNWidgets(2));
    expect(find.byType(BookRecords), findsOneWidget);
    expect(find.text('中断'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  forEachSize('a year', (tester, width, scale) async {
    final state = await _load(tester, _books);
    await _pump(tester, state, width: width, scale: scale);
    await _openYear(tester, '${_now.year - 1}');
    expect(tester.widget<CoversCalendar>(find.byType(CoversCalendar)).year,
        _now.year - 1);
    expect(tester.takeException(), isNull);
  });

  forEachSize('the first numbers, and the others once asked for',
      (tester, width, scale) async {
    Statistics.details.value = false;
    final state = await _load(tester, _books);
    await _pump(tester, state, width: width, scale: scale, booksGoal: 40);
    expect(find.byType(StreakCard), findsOneWidget);
    expect(find.text('平均評価'), findsOneWidget);
    expect(find.text('平均ページ数'), findsNothing);
    expect(find.byType(MonthChart), findsNothing);
    await tester.ensureVisible(find.text('くわしく見る'));
    await tester.tap(find.text('くわしく見る'));
    await tester.pumpAndSettle();
    expect(find.text('平均ページ数'), findsOneWidget);
    expect(find.byType(MonthChart), findsNWidgets(2));
    expect(find.text('とじる'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every theme', (tester) async {
    final state = await _load(tester, _books);
    for (final theme in themes.values) {
      await _pump(tester, state, theme: theme, booksGoal: 10);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('what nothing is known of is left out', (tester) async {
    ReadingLog.entries.value = [];
    final book = _book(1, '雪国', null, pages: null, rating: null);
    await _pump(tester, await _load(tester, [book]));
    expect(find.byType(MonthChart), findsNothing);
    expect(find.byType(BookRecords), findsNothing);
    expect(find.text('平均評価'), findsNothing);
    expect(find.text('平均ページ数'), findsNothing);
    expect(find.text('読了した本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a book that is the most twice is there once', (tester) async {
    final state = await _load(tester, _books);
    await _pump(tester, state);
    final records =
        tester.widget<BookRecords>(find.byType(BookRecords)).records;
    expect(records.map((e) => e.book.title),
        ['世界の終りとハードボイルド・ワンダーランド', '雪国', '百年の孤独']);
    expect(records[1].marks.map((e) => e.key), ['最も短い本', '最も速く読んだ本']);
  });

  Future<void> pumpChart(
    WidgetTester tester, {
    required List<int> paper,
    List<int>? ebooks,
    ValueChanged<int>? onTap,
  }) =>
      pumpAt(
        tester,
        MonthChart(
          paper: paper,
          ebooks: ebooks ?? List.filled(12, 0),
          audiobooks: List.filled(12, 0),
          valueText: (number) => '$number冊',
          onMonthTap: onTap,
        ),
        width: 360,
        scale: 1,
      );

  testWidgets('a month with books opens them, one without does nothing',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final tapped = <int>[];
    await pumpChart(tester,
        paper: [3, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 7], onTap: tapped.add);
    await tester.tap(find.bySemanticsLabel('3月 1冊'));
    await tester.tap(find.bySemanticsLabel('2月 0冊'));
    await tester.tap(find.bySemanticsLabel('12月 7冊'));
    expect(tapped, [3, 12]);
    // for screen readers too
    expect(
      tester.getSemantics(find.bySemanticsLabel('1月 3冊')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('the formats are named unless all are paper', (tester) async {
    final paper = [3, ...List.filled(11, 0)];
    await pumpChart(tester, paper: paper);
    expect(find.textContaining('紙の本'), findsNothing);
    await pumpChart(tester,
        paper: paper, ebooks: [0, 2, ...List.filled(10, 0)]);
    expect(find.textContaining('紙の本 3冊'), findsOneWidget);
    expect(find.textContaining('電子書籍 2冊'), findsOneWidget);
    expect(find.textContaining('オーディオブック'), findsNothing);
    await pumpChart(tester,
        paper: List.filled(12, 0), ebooks: [0, 2, ...List.filled(10, 0)]);
    expect(find.textContaining('電子書籍 2冊'), findsOneWidget);
  });

  test('the lines of a chart are at round, whole numbers', () {
    expect([1, 4, 5, 8, 9, 21, 1248].map(chartStep), [1, 1, 2, 2, 5, 10, 500]);
    for (var most = 1; most < 3000; most++) {
      expect((most / chartStep(most)).ceil(), inInclusiveRange(1, 4));
    }
  });

  group('what was seen', () {
    String id(int n) => '00000000-0000-4000-8000-${'$n'.padLeft(12, '0')}';
    const at = '2026-12-01T00:00:00Z';
    var entries = 0;
    Map<String, Object?> entry(int work, String date, [int? rating]) => {
          'id': id(100 + ++entries),
          'work_id': id(work),
          'type': 'viewing',
          'date': date,
          if (rating != null) 'rating': rating,
          'created': at,
          'updated': at,
        };
    final year = _now.year;

    setUp(() {
      ReadingLog.entries.value = const [];
      Statistics.of.value = StatsOf.all;
      Diary.current.value = DiaryFile([
        for (final work in const [
          [1, 'movie', 'ハウルの動く城'],
          [2, 'movie', 'エブリシング・エブリウェア・オール・アット・ワンス'],
          [3, 'drama', '孤独のグルメ'],
          [4, 'anime', '葬送のフリーレン'],
        ])
          {
            'id': id(work[0] as int),
            'kind': work[1],
            'title': work[2],
            'created': at,
            'updated': at,
          },
      ], [
        entry(1, '$year-01-03', 50),
        entry(2, '$year-02-03', 25),
        for (var i = 1; i < 13; i++)
          entry(3, '$year-01-${'$i'.padLeft(2, '0')}'),
        entry(4, '${year - 2}-05-01', 45),
      ]);
    });
    tearDown(() => Diary.current.value = const DiaryFile([], []));

    Future<void> pump(WidgetTester tester, StatsLoaded? state,
        {double width = 412, double scale = 1}) async {
      final challenge = ChallengeBloc();
      addTearDown(challenge.close);
      await pumpAt(
        tester,
        BlocProvider.value(
          value: challenge,
          child: Statistics(
              state: state, books: const [], setChallenge: (_, __, ___) {}),
        ),
        width: width,
        scale: scale,
        height: 5200,
      );
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, int year) =>
        _openYear(tester, '$year');

    forEachSize('has its years without a book finished',
        (tester, width, scale) async {
      await pump(tester, null, width: width, scale: scale);
      expect(find.byType(Segments<StatsOf>), findsNothing);
      expect(find.text('ハウルの動く城'), findsWidgets);
      await open(tester, year);
      expect(find.textContaining('12件', findRichText: true), findsWidgets);
      expect(find.text('気に入った作品'), findsOneWidget);
      // not one with ★2.5; the log before it has all
      Finder liked(String text) =>
          find.descendant(of: find.byType(SeenYear), matching: find.text(text));
      expect(liked('★2.5'), findsNothing);
      expect(liked('葬送のフリーレン'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    forEachSize('all of the page is of what is chosen above it',
        (tester, width, scale) async {
      final state = await _load(tester, _books);
      Future<void> choose(String of) async {
        await tester.tap(find.descendant(
            of: find.byType(Segments<StatsOf>), matching: find.text(of)));
        await tester.pumpAndSettle();
      }

      StatsOf calendar() =>
          tester.widget<CoversCalendar>(find.byType(CoversCalendar)).of;
      await pump(tester, state, width: width, scale: scale);
      // the first numbers of both
      expect(tester.widget<SeenYear>(find.byType(SeenYear)).figuresOnly, true);
      expect(find.text('読了した本'), findsOneWidget);
      expect(find.byType(BookRecords), findsNothing);
      await choose('鑑賞');
      expect(calendar(), StatsOf.seen);
      expect(tester.widget<SeenYear>(find.byType(SeenYear)).figuresOnly, false);
      expect(find.text('読了した本'), findsNothing);
      await choose('本');
      expect(calendar(), StatsOf.books);
      expect(find.byType(SeenYear), findsNothing);
      expect(find.byType(BookRecords), findsOneWidget);
      expect(find.text('ハウルの動く城'), findsNothing);
      // it stays in another year
      await open(tester, year - 1);
      expect(calendar(), StatsOf.books);
      expect(find.byType(BookRecords), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('what it is of is swiped between', (tester) async {
      final state = await _load(tester, _books);
      await pump(tester, state);
      Future<void> swipe(double by) async {
        await tester.flingFrom(const Offset(200, 300), Offset(by, 0), 1000);
        await tester.pumpAndSettle();
      }

      StatsOf calendar() =>
          tester.widget<CoversCalendar>(find.byType(CoversCalendar)).of;
      await swipe(-300);
      expect([Statistics.of.value, calendar()], [StatsOf.books, StatsOf.books]);
      await swipe(-300);
      expect([Statistics.of.value, calendar()], [StatsOf.seen, StatsOf.seen]);
      // nothing after the last
      await swipe(-300);
      expect([Statistics.of.value, calendar()], [StatsOf.seen, StatsOf.seen]);
      await swipe(300);
      expect([Statistics.of.value, calendar()], [StatsOf.books, StatsOf.books]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a goal being typed and the month stay when swiped away',
        (tester) async {
      final state = await _load(tester, _books);
      await pump(tester, state);
      await open(tester, year - 1);
      Future<void> swipe(double by) async {
        await tester.flingFrom(const Offset(200, 300), Offset(by, 0), 1000);
        await tester.pumpAndSettle();
      }

      String month() =>
          tester.widget<MonthTotals>(find.byType(MonthTotals)).month;
      await swipe(-300);
      await tester.tap(find.byTooltip('前の月'));
      await tester.pumpAndSettle();
      final chosen = month();
      await tester.tap(find.byIcon(Icons.flag_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '77');
      await swipe(-300);
      expect(Statistics.of.value, StatsOf.seen);
      expect(month(), chosen);
      expect(find.text('77'), findsNothing);
      await swipe(300);
      expect(find.text('77'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the year chosen stays when others come', (tester) async {
      await pump(tester, null);
      await open(tester, year - 2);
      expect(find.text('葬送のフリーレン'), findsWidgets);
      final diary = Diary.current.value;
      Diary.current.value = DiaryFile(diary.works, [
        ...diary.entries,
        entry(1, '$year-06-01'),
        entry(1, '${year - 1}-06-01'),
        // before the tabs had four digits, and one of no date
        entry(1, '0099'),
        entry(1, ''),
      ]);
      await tester.pumpAndSettle();
      expect(tester.widget<SeenYear>(find.byType(SeenYear)).year, year - 2);
      await open(tester, 99);
      expect(tester.widget<SeenYear>(find.byType(SeenYear)).year, 99);
      expect(find.text('ハウルの動く城'), findsNothing);
      expect(tester.takeException(), isNull);
      // the year is gone with its last viewing
      Diary.current.value = diary;
      await tester.pumpAndSettle();
      expect(tester.widget<SeenYear>(find.byType(SeenYear)).year, isNull);
    });

    testWidgets('nothing read or seen says what comes here', (tester) async {
      Diary.current.value = const DiaryFile([], []);
      await pump(tester, null);
      expect(find.byType(PopupMenuButton<VoidCallback>), findsNothing);
      expect(find.textContaining('ここに統計が表示されます'), findsOneWidget);
    });
  });
}
