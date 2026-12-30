import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_import_progress.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/statistics_screen/seen_month_screen.dart';
import 'package:openreads/ui/statistics_screen/widgets/month_chart.dart';
import 'package:openreads/ui/statistics_screen/widgets/seen_year.dart';

import 'harness.dart';

const _film = 'a1b2c3d4-0000-4000-8000-000000000001';

DiaryRow _e(int n, String date, [String type = diaryViewing]) => {
      'id': 'a1b2c3d4-0000-4000-8000-${'${100 + n}'.padLeft(12, '0')}',
      'work_id': _film,
      'type': type,
      'date': date,
      'text': '感想$n',
      'created': '2026-12-21T01:00:0${n}Z',
      'updated': '2026-12-21T01:00:0${n}Z',
    };

void main() {
  setUpAll(setUpUi);
  setUp(() => Diary.current.value = DiaryFile([
        {
          'id': _film,
          'kind': 'movie',
          'title': 'PERFECT DAYS',
          'created': '2026-12-21T01:00:00Z',
          'updated': '2026-12-21T01:00:00Z',
        }
      ], [
        _e(1, '2026-07-21'),
        _e(2, '2026-07'),
        _e(3, '2026-07-20', diaryNote),
        _e(4, '2026-08-01'),
        _e(5, '2024-07-01'),
        _e(6, '2024'),
      ]));
  tearDown(() => Diary.current.value = const DiaryFile([], []));

  Set<String> shown(WidgetTester tester) => {
        for (final item
            in tester.widgetList<DiaryEntryItem>(find.byType(DiaryEntryItem)))
          item.item.entry!['date'] as String,
      };

  forEachSize('a month of a year has its viewings',
      (tester, width, scale) async {
    await pumpAt(tester, const SeenMonthScreen(year: 2026, month: 7),
        width: width, scale: scale, height: 2000);
    expect(find.text('2026年7月に観た作品'), findsOneWidget);
    expect(shown(tester), {'2026-07-21', '2026-07'});
  });

  testWidgets('a bar of the chart opens the month of every year',
      (tester) async {
    await pumpAt(tester,
        SingleChildScrollView(child: SeenYear(diary: Diary.current.value)),
        width: 360, scale: 1, height: 2000);
    tester.widget<MonthChart>(find.byType(MonthChart)).onMonthTap!(7);
    await tester.pumpAndSettle();
    expect(find.text('7月に観た作品'), findsOneWidget);
    expect(shown(tester), {'2026-07-21', '2026-07', '2024-07-01'});
    expect(find.text('2024年7月'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('work under way is told, and can not be closed', (tester) async {
    late NavigatorState navigator;
    await pumpAt(tester, Builder(builder: (context) {
      navigator = Navigator.of(context);
      return const SizedBox();
    }), width: 360, scale: 1);
    final work = withDiaryProgress(navigator, '作品を取り込んでいます', () async {
      await Future<void>.delayed(const Duration(seconds: 1));
      return 3;
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('作品を取り込んでいます'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('作品を取り込んでいます'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(await work, 3);
    await tester.pumpAndSettle();
    expect(find.text('作品を取り込んでいます'), findsNothing);
  });
}
