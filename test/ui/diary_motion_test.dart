import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_screen.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';

import 'harness.dart';

const _film = 'a1b2c3d4-0000-4000-8000-000000000001';
const _stamp = '2026-01-01T00:00:00Z';

DiaryRow _entry(int n, String date) => {
      'id': 'a1b2c3d4-0000-4000-8000-0000000001${n.toString().padLeft(2, '0')}',
      'work_id': _film,
      'type': 'viewing',
      'date': date,
      'text': '何度観ても泣いてしまう。' * 6,
      'created': _stamp,
      'updated': _stamp,
    };

DiaryFile _diary() {
  final today = Diary.today();
  return DiaryFile([
    {
      'id': _film,
      'kind': 'movie',
      'title': '世界の中心で、愛をさけぶ とても長い題名の映画 完全版',
      'year': 2004,
      'created': _stamp,
      'updated': _stamp,
    }
  ], [
    // seen often: the same cover is on the timeline many times
    for (var i = 0; i < 6; i++) _entry(i, i == 0 ? today : '200$i-01-02'),
  ]);
}

void main() {
  setUpAll(setUpUi);
  setUp(() {
    DiaryScreen.wall.value = false;
    DiaryScreen.queue.value = false;
    Diary.current.value = _diary();
  });
  tearDown(() => Diary.current.value = const DiaryFile([], []));

  // the covers there while the page changes, by the middle of the way
  Future<Rect> midway(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final flying = find.descendant(
        of: find.byType(Overlay).first,
        matching: find.byWidgetPredicate((widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            ((widget.decoration as BoxDecoration).boxShadow ?? const []).any(
                (shadow) => shadow.offset.dy > 0 && shadow.blurRadius > 1)));
    return flying.evaluate().isEmpty ? Rect.zero : tester.getRect(flying.first);
  }

  forEachSize('the cover pressed is carried to the work and back',
      (tester, width, scale) async {
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    final pressed = find
        .descendant(
            of: find.byType(DiaryEntryItem),
            matching: find.byType(DiaryCoverImage))
        .first;
    final from = tester.getRect(pressed);
    await tester.tap(pressed);
    final way = await midway(tester);
    expect(way.width, greaterThan(from.width));
    await tester.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);

    // as large as opened, then in the bar beside the title
    final cover = find.byTooltip('表紙を表示・変更');
    expect(tester.getSize(cover).width, greaterThan(way.width * 0.5));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.getSize(cover).height, moreOrLessEquals(44, epsilon: 0.1));
    expect(tester.getRect(cover).bottom, lessThan(kToolbarHeight));
    final said = find.ancestor(
        of: find.text(Diary.current.value.works.first['title'] as String).first,
        matching: find.byType(Opacity));
    expect(tester.widget<Opacity>(said.first).opacity, 1);
    expect(tester.takeException(), isNull);

    // it can be pressed there as well, though the bar is over it
    await tester.tap(cover);
    final photos = find.text('写真から選ぶ');
    // looks for a picture of the user's own first, in real time
    for (var i = 0; i < 100 && photos.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
    expect(photos, findsOneWidget);
    Navigator.of(tester.element(photos)).pop();
    await tester.pumpAndSettle();

    // turned back before it is all there
    await tester.tap(find.byType(BackButton));
    expect((await midway(tester)).width, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.byType(WorkScreen), findsNothing);
    expect(tester.getRect(pressed), from);
  });

  testWidgets('going back at once leaves no cover on the way', (tester) async {
    await pumpAt(tester, const DiaryScreen(), width: 360, scale: 1);
    final covers = find.byType(DiaryCoverImage);
    final before = covers.evaluate().length;
    await tester.tap(covers.at(1));
    await midway(tester);
    Navigator.of(tester.element(find.byType(WorkScreen))).pop();
    await tester.pumpAndSettle();
    expect(covers.evaluate(), hasLength(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing is carried with animations off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpAt(tester, const DiaryScreen(), width: 360, scale: 1);
    await tester.tap(find.byType(DiaryCoverImage).first);
    expect(await midway(tester), Rect.zero);
    await tester.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('the cover of a day is carried from the calendar',
      (tester) async {
    await pumpAt(
        tester,
        const Scaffold(
            body: SingleChildScrollView(child: CoversCalendar(books: []))),
        width: 360,
        scale: 1);
    await tester.tap(find.byType(DiaryCoverImage).first);
    await tester.pumpAndSettle();
    await tester.tap(find
        .descendant(
            of: find.byType(DiaryEntryItem),
            matching: find.byType(DiaryCoverImage))
        .first);
    expect((await midway(tester)).width, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);

    // another film has the day by now, and isn't what comes back
    final diary = Diary.current.value;
    const other = 'a1b2c3d4-0000-4000-8000-000000000002';
    Diary.current.value = DiaryFile([
      ...diary.works,
      {...diary.works.first, 'id': other, 'title': '別の映画'},
    ], [
      {...diary.entries.first, 'work_id': other},
      ...diary.entries.skip(1),
    ]);
    await tester.pump();
    Navigator.of(tester.element(find.byType(WorkScreen))).pop();
    expect(await midway(tester), Rect.zero);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('only an entry just logged is put down', (tester) async {
    double seen(int row) => tester
        .widget<FadeTransition>(find
            .descendant(
                of: find.byType(DiaryLanding).at(row),
                matching: find.byType(FadeTransition))
            .first)
        .opacity
        .value;
    await pumpAt(tester, const DiaryScreen(), width: 360, scale: 1);
    expect(seen(0), 1);
    final diary = Diary.current.value;
    final added = _entry(50, Diary.today())
      ..['created'] = '2026-12-31T00:00:00Z';
    DiaryLanding.expect(added['id']);
    Diary.current.value = DiaryFile(diary.works, [...diary.entries, added]);
    await tester.pump();
    final hidden = [for (var i = 0; i < 2; i++) seen(i)];
    expect(hidden..sort(), [0, 1]);
    await tester.pumpAndSettle();
    expect([seen(0), seen(1)], [1, 1]);
  });
}
