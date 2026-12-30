import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/database/ja_columns.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/ui/diary_screen/diary_cover_choice.dart';
import 'package:openreads/logic/diary/diary_lookup.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/main.dart' show snackbarKey;
import 'package:openreads/resources/wikidata_search.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_screen.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'harness.dart';

const _spirited = 'a1b2c3d4-0000-4000-8000-000000000001';
const _long = 'a1b2c3d4-0000-4000-8000-000000000002';
const _unseen = 'a1b2c3d4-0000-4000-8000-000000000003';

String _id(int n) => 'a1b2c3d4-0000-4000-8000-${n.toString().padLeft(12, '0')}';

DiaryRow _w(String id, String title, [Map<String, Object?> more = const {}]) =>
    {
      'id': id,
      'kind': 'movie',
      'title': title,
      'created': '2026-12-21T01:00:00Z',
      'updated': '2026-12-21T01:00:00Z',
      ...more,
    };

DiaryRow _e(int n, String work, [Map<String, Object?> more = const {}]) => {
      'id': _id(100 + n),
      'work_id': work,
      'type': 'viewing',
      'created': '2026-12-21T01:00:0${n}Z',
      'updated': '2026-12-21T01:00:0${n}Z',
      ...more,
    };

final _diary = DiaryFile([
  _w(_spirited, '千と千尋の神隠し', {
    'year': 2001,
    'creators': '宮崎駿',
    'original_title': 'Spirited Away',
  }),
  _w(_long, 'ドクター・ストレンジラブ または私は如何にして心配するのを止めて水爆を愛するようになったか', {
    'year': 1964,
    'creators': 'スタンリー・キューブリック、ピーター・セラーズ、ジョージ・C・スコット',
  }),
  _w(_unseen, 'まだ観ていない映画'),
], [
  _e(1, _spirited, {
    'date': '2026-12-20',
    'rating': 45,
    'text': '湯屋の階段を降りる場面で息を止めていた。二十年ぶりに観ても、最後の振り返らない背中で泣いてしまう。',
    'place': '新宿ピカデリー',
    'with_whom': '妹',
  }),
  _e(2, _spirited, {'date': '2001-07'}),
  _e(3, _long, {'date': '2026', 'part': '第1部'}),
  _e(4, _long, {'type': 'note', 'text': '日付のない感想'}),
  _e(5, _long, {'type': 'rewatch_later', 'date': '2026-12-01'}),
]);

// chips choosing a kind, not a date
final _kindChips = find.descendant(
    of: find.byType(DiaryKindChips), matching: find.byType(ChoiceChip));

// the list, not the horizontal scrollable of a text field
final _list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down);

void main() {
  setUpAll(setUpUi);
  setUp(() {
    Diary.current.value = _diary;
    DiaryScreen.queue.value = false;
    DiaryScreen.wall.value = false;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(
      () => Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]));

  forEachSize('the timeline fits', (tester, width, scale) async {
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
  });

  forEachSize('the works fit', (tester, width, scale) async {
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    await tester.tap(find.byTooltip('作品ごとに表示'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('まだ観ていない映画'), 200,
        scrollable: _list.last);
    expect(find.text('まだ観ていない映画'), findsOneWidget);
    await tester.tap(find.byTooltip('時系列で表示'));
    await tester.pumpAndSettle();
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
  });

  final queue = DiaryFile([
    {..._diary.works[0], 'wanted': '2026-12-22T00:00:00Z'},
    _diary.works[1],
    {..._diary.works[2], 'wanted': '2026-12-22T01:00:00Z'},
  ], _diary.entries);

  forEachSize('the queue to see fits', (tester, width, scale) async {
    Diary.current.value = queue;
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    await tester.tap(find.text('観たい 2'));
    await tester.pumpAndSettle();
    expect(DiaryScreen.queue.value, isTrue);
    expect(find.byType(DiaryCoverImage), findsNWidgets(2));
    // the button that has nothing to switch can't be pressed
    expect(find.byTooltip('作品ごとに表示').hitTestable(), findsNothing);
    await tester.tap(find.text('記録'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('作品ごとに表示'));
    await tester.pumpAndSettle();
    // told once, not under まだ観ていない again
    expect(find.text('まだ観ていない'), findsNothing);
    expect(find.text('まだ観ていない映画'), findsNothing);
  });

  testWidgets('the records and the queue are swiped between', (tester) async {
    Diary.current.value = queue;
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    await tester.fling(_list.last, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(DiaryScreen.queue.value, isTrue);
    expect(find.text('まだ観ていない映画'), findsOneWidget);
    expect(find.textContaining('湯屋の階段'), findsNothing);
    await tester.fling(_list.last, const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(DiaryScreen.queue.value, isFalse);
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a kind not on the side swiped to filters nothing there',
      (tester) async {
    Diary.current.value = DiaryFile([
      _w(_spirited, 'アニメの作品', {'kind': 'anime'}),
      _w(_long, 'ドラマの作品', {'kind': 'drama'}),
      _w(_unseen, 'まだ観ていない映画', {'wanted': '2026-12-22T01:00:00Z'}),
    ], [
      _e(1, _spirited, {'date': '2026-12-20'}),
      _e(2, _long, {'date': '2026-12-19'}),
    ]);
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    await tester.tap(find.byTooltip('絞り込む'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'アニメ'));
    await tester.pumpAndSettle();
    expect(find.text('ドラマの作品'), findsNothing);
    await tester.fling(_list.last, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(DiaryScreen.queue.value, isTrue);
    expect(find.text('まだ観ていない映画'), findsOneWidget);
  });

  testWidgets('what is written of a work to see is with the records',
      (tester) async {
    Diary.current.value = DiaryFile(queue.works, [
      _e(1, _unseen, {'type': 'note', 'text': '予告編がよかった'}),
    ]);
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    expect(find.text('予告編がよかった'), findsOneWidget);
    await tester.tap(find.byTooltip('作品ごとに表示'));
    await tester.pumpAndSettle();
    expect(find.text('まだ観ていない映画'), findsOneWidget);
  });

  testWidgets('works to see and no records lead to the queue', (tester) async {
    Diary.current.value = DiaryFile([queue.works[2]], const []);
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    await tester.tap(find.text('観たい作品を見る（1件）'));
    await tester.pumpAndSettle();
    expect(find.text('まだ観ていない映画'), findsOneWidget);
  });

  forEachSize('the filter leaves room for what is found, keyboard up',
      (tester, width, scale) async {
    Diary.current.value = DiaryFile([
      for (var i = 0; i < 4; i++)
        {..._diary.works[0], 'id': _id(i + 1), 'kind': diaryKinds[i]},
    ], _diary.entries);
    await pumpAt(tester, const DiaryScreen(),
        width: width, scale: scale, height: 320);
    await tester.tap(find.byTooltip('絞り込む'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ListView).last).height, greaterThan(80));
  });

  testWidgets('a title typed filters the records, the wall and the queue',
      (tester) async {
    Diary.current.value = queue;
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('絞り込む'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '千と');
    await tester.pumpAndSettle();
    final items =
        tester.widgetList<DiaryEntryItem>(find.byType(DiaryEntryItem));
    expect(items.map((e) => e.item.work!['id']).toSet(), {_spirited});
    await tester.tap(find.byTooltip('作品ごとに表示'));
    await tester.pumpAndSettle();
    expect(find.byType(DiaryCoverImage), findsOneWidget);
    await tester.tap(find.text('観たい 2'));
    await tester.pumpAndSettle();
    expect(find.byType(DiaryCoverImage), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ない題名');
    await tester.pumpAndSettle();
    expect(find.text('条件に合う作品がありません'), findsOneWidget);
    // what is on the other side is told of
    await tester.enterText(find.byType(TextField), 'ストレンジラブ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('記録に1件あります'));
    await tester.pumpAndSettle();
    expect(find.byType(DiaryCoverImage), findsOneWidget);
    await tester.tap(find.text('観たい 2'));
    await tester.pumpAndSettle();
    // closed, it filters nothing
    await tester.tap(find.byTooltip('絞り込みをやめる'));
    await tester.pumpAndSettle();
    expect(find.byType(DiaryCoverImage), findsNWidgets(2));
  });

  testWidgets(
      'the title typed is cleared alone, and the filter ended from home',
      (tester) async {
    Diary.current.value = queue;
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1);
    await tester.tap(find.byTooltip('絞り込む'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ない題名');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('消去'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ない題名');
    await tester.pumpAndSettle();
    DiaryScreen.filtering.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
  });

  final going = DiaryFile([
    {..._diary.works[0], 'kind': 'anime'},
    {..._diary.works[1], 'kind': 'drama'},
  ], [
    _e(1, _spirited, {'date': Diary.today(), 'part': '第2シーズン 第109話'}),
    _e(2, _long, {'date': Diary.today(), 'part': 'S2E3'}),
  ]);

  forEachSize('what to go on with fits', (tester, width, scale) async {
    Diary.current.value = going;
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    expect(find.text('続きから'), findsOneWidget);
    expect(find.text('第2シーズン 第110話を観た'), findsOneWidget);
    expect(find.text('S2E4を観た'), findsOneWidget);
    await pumpAt(tester, const WorkScreen(workId: _spirited),
        width: width, scale: scale);
    await pumpAt(tester, EntrySheet(type: diaryViewing, work: going.works[0]),
        width: width, scale: scale);
    expect(find.text('第2シーズン 第110話'), findsOneWidget);
  });

  forEachSize('the sheet to want a work fits', (tester, width, scale) async {
    await pumpAt(tester, const EntrySheet(type: diaryViewing, want: true),
        width: width, scale: scale);
    await tester.enterText(find.byType(TextField), '千');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('千と千尋の神隠し'), findsOneWidget);
    expect(find.text('「千」を観たいに追加'), findsOneWidget);
  });

  forEachSize('a work fits', (tester, width, scale) async {
    await pumpAt(tester, const WorkScreen(workId: _long),
        width: width, scale: scale);
    await tester.scrollUntilVisible(find.text('日付のない感想'), 200,
        scrollable: _list);
    expect(find.text('日付のない感想'), findsOneWidget);
  });

  forEachSize('the entry sheet fits', (tester, width, scale) async {
    await pumpAt(
      tester,
      EntrySheet(
        entry: _diary.entries.first,
        work: _diary.works.first,
        type: diaryViewing,
      ),
      width: width,
      scale: scale,
    );
    expect(find.text('千と千尋の神隠し'), findsWidgets);
  });

  testWidgets('an empty diary asks for the first record', (tester) async {
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    await pumpAt(tester, const DiaryScreen(), width: 360, scale: 1.0);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('a timeline whose entries were all deleted asks for one',
      (tester) async {
    Diary.current.value = DiaryFile([_diary.works.first], const <DiaryRow>[]);
    await pumpAt(tester, const DiaryScreen(), width: 360, scale: 1.0);
    expect(find.text('最初の1本を記録する'), findsOneWidget);
  });

  testWidgets('a date after today or long ago opens the pickers',
      (tester) async {
    for (final date in ['2099-01-01', '1850-06', '1066']) {
      await pumpAt(
        tester,
        EntrySheet(
          key: ValueKey(date),
          entry: {..._diary.entries.first, 'date': date},
          work: _diary.works.first,
          type: diaryViewing,
        ),
        width: 412,
        scale: 1.0,
      );
      for (final pick in ['日付を選ぶ', '年だけ', '年と月だけ']) {
        await tester.tap(find.byType(ChoiceChip).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(pick));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$date, $pick');
        // the picker and the sheet of choices
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('an entry of the timeline opens to be edited, its title the work',
      (tester) async {
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1.0);
    await tester.tap(find.textContaining('湯屋の階段'));
    await tester.pumpAndSettle();
    expect(find.byType(EntrySheet), findsOneWidget);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('千と千尋の神隠し', findRichText: true).first);
    await tester.pumpAndSettle();
    expect(find.byType(WorkScreen), findsOneWidget);
  });

  testWidgets('a note of the day of a viewing is under it', (tester) async {
    Diary.current.value = DiaryFile(_diary.works, [
      _e(1, _spirited, {'date': '2026-12-20', 'text': '観た'}),
      _e(2, _spirited, {'date': '2026-12-20', 'type': 'note', 'text': '後で'}),
    ]);
    await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1.0);
    // one row of the title, the note folded under it
    expect(find.textContaining('千と千尋の神隠し', findRichText: true), findsOneWidget);
    expect(find.text('後で'), findsOneWidget);
  });

  forEachSize('a title being chosen fits', (tester, width, scale) async {
    await pumpAt(tester, const EntrySheet(type: diaryViewing),
        width: width, scale: scale);
    await tester.enterText(find.byType(TextField).first, '千');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('千と千尋の神隠し'), findsOneWidget);
    expect(find.textContaining('新しい作品として記録'), findsOneWidget);
  });

  // Wikidata answering after a pause, or out of reach
  void lookUpWith(Future<http.Response> Function(http.Request) answer) {
    DiaryLookup.search = WikidataSearch(client: MockClient(answer));
    DiaryLookup.enabled.value = true;
    DiaryLookup.isNoticed = true;
    addTearDown(() {
      DiaryLookup.enabled.value = false;
      DiaryLookup.search = WikidataSearch();
    });
  }

  Future<http.Response> found(http.Request request) async {
    final body = request.url.host == 'query.wikidata.org'
        ? File('test/fixtures/wikidata/sparql.json')
            .readAsStringSync()
            .replaceAll('"シュレック2"', '"千と二"')
        : jsonEncode({
            'query': {
              'search': [
                {'title': 'Q117663112'},
                {'title': 'Q485983'},
              ],
            },
          });
    return http.Response.bytes(utf8.encode(body), 200);
  }

  // what is on the sheet above what Wikidata gives, where it is
  List<Offset> above(WidgetTester tester, String status) => [
        tester.getTopLeft(find.byType(TextField).first),
        tester.getTopLeft(find.text('千と千尋の神隠し')),
        tester.getTopLeft(find.text('「千と」を新しい作品として記録')),
        tester.getTopLeft(find.text(status)),
        tester.getTopLeft(find.widgetWithText(FilledButton, '保存')),
      ];

  forEachSize('what Wikidata gives late moves nothing',
      (tester, width, scale) async {
    lookUpWith(found);
    await pumpAt(tester, const EntrySheet(type: diaryViewing),
        width: width, scale: scale);
    await tester.enterText(find.byType(TextField).first, '千と');
    await tester.pump(const Duration(milliseconds: 100));
    final before = above(tester, 'Wikidataで探しています');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('千と二'), findsOneWidget);
    expect(above(tester, 'Wikidataから'), before);
  });

  forEachSize('Wikidata out of reach moves nothing',
      (tester, width, scale) async {
    lookUpWith((_) async => throw const SocketException('offline'));
    await pumpAt(tester, const EntrySheet(type: diaryViewing),
        width: width, scale: scale);
    await tester.enterText(find.byType(TextField).first, '千と');
    await tester.pump(const Duration(milliseconds: 100));
    final before = above(tester, 'Wikidataで探しています');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('もう一度試す'), findsOneWidget);
    expect(above(tester, 'Wikidataにつながりません'), before);
  });

  forEachSize('asking whether to show posters', (tester, width, scale) async {
    SharedPreferences.setMockInitialValues({});
    DiaryCovers.enabled.value = null;
    DiaryCovers.loaded.value = true;
    addTearDown(() => DiaryCovers.enabled.value = false);
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    expect(find.text('作品のポスターを表示しますか？'), findsOneWidget);
    await tester.tap(find.text('表示しない'));
    await tester.pumpAndSettle();
    expect(find.text('作品のポスターを表示しますか？'), findsNothing);
    expect(DiaryCovers.enabled.value, isFalse);
  });

  testWidgets('before typing, a work is a tap away', (tester) async {
    await pumpAt(tester, const EntrySheet(type: diaryViewing),
        width: 412, scale: 1.0);
    // the unseen first
    final chips = tester.widgetList<ActionChip>(find.byType(ActionChip));
    expect((chips.first.label as Text).data, 'まだ観ていない映画');
    await tester.tap(find.widgetWithText(ActionChip, '千と千尋の神隠し'));
    await tester.pumpAndSettle();
    expect(find.textContaining('記録すると3回観たことに'), findsOneWidget);
  });

  group('kinds', () {
    const anime = 'a1b2c3d4-0000-4000-8000-000000000004';
    final mixed = DiaryFile([
      ..._diary.works,
      _w(anime, '葬送のフリーレン', {
        'kind': 'anime',
        'year': 2023,
        'created': '2026-12-21T02:00:00Z',
      }),
    ], [
      ..._diary.entries,
      _e(6, anime, {'date': '2026-12-10'}),
      _e(7, anime, {'date': '2026-12-17'}),
    ]);

    Future<void> showWorks(WidgetTester tester) async {
      await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1.0);
      await tester.tap(find.byTooltip('作品ごとに表示'));
      await tester.pumpAndSettle();
    }

    testWidgets('one kind is not filtered by', (tester) async {
      await showWorks(tester);
      await tester.tap(find.byTooltip('絞り込む'));
      await tester.pumpAndSettle();
      expect(find.text('すべて'), findsNothing);
    });

    testWidgets('records of kinds are filtered by', (tester) async {
      Diary.current.value = mixed;
      await showWorks(tester);
      await tester.tap(find.byTooltip('絞り込む'));
      await tester.pumpAndSettle();
      expect(find.text('すべて'), findsOneWidget);
      // only the kinds there are
      expect(find.widgetWithText(ChoiceChip, 'ドラマ'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'アニメ'));
      await tester.pumpAndSettle();
      expect(find.text('葬送のフリーレン'), findsOneWidget);
      expect(find.text('千と千尋の神隠し'), findsNothing);

      // the timeline too, with the counts of what is shown
      await tester.tap(find.byTooltip('時系列で表示'));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryEntryItem), findsNWidgets(2));
      expect(find.text('2件'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'すべて'));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryEntryItem), findsWidgets);
      expect(find.text('2件'), findsNothing);
    });

    testWidgets('episodes are counted, not seen again', (tester) async {
      Diary.current.value = mixed;
      await showWorks(tester);
      expect(find.text('2件'), findsOneWidget);
      // a movie seen twice still is
      expect(find.text('★4.5  2回'), findsOneWidget);

      await tester.tap(find.byTooltip('時系列で表示'));
      await tester.pumpAndSettle();
      final frieren = find.textContaining('葬送のフリーレン', findRichText: true);
      expect(frieren, findsNWidgets(2));
      // only the movie seen again is said to be
      expect(find.textContaining('回目', findRichText: true), findsOneWidget);
    });

    testWidgets('a work of episodes has entries, not viewings', (tester) async {
      Diary.current.value = mixed;
      await pumpAt(tester, const WorkScreen(workId: anime),
          width: 412, scale: 1.0);
      expect(find.textContaining('2件'), findsOneWidget);
      expect(find.text('アニメ · 2023'), findsOneWidget);
      expect(find.textContaining('2回目'), findsNothing);
      expect(find.textContaining('初めて ·'), findsNothing);
    });

    testWidgets('a new title is of the kind of the work made last',
        (tester) async {
      Diary.current.value = mixed;
      await pumpAt(tester, const EntrySheet(type: diaryViewing),
          width: 412, scale: 1.0);
      expect(_kindChips, findsNothing);
      await tester.enterText(find.widgetWithText(TextField, '題名'), '薬屋のひとりごと');
      await tester.pumpAndSettle();
      final chosen = tester
          .widgetList<ChoiceChip>(_kindChips)
          .where((chip) => chip.selected);
      expect((chosen.single.label as Text).data, 'アニメ');
    });
    testWidgets('a month of episodes counts entries, not films',
        (tester) async {
      Diary.current.value = mixed;
      await pumpAt(tester, const DiaryScreen(), width: 412, scale: 1.0);
      expect(find.text('3件'), findsOneWidget);
      expect(find.text('3本'), findsNothing);
    });

    testWidgets('a work of episodes goes on, from when it was started',
        (tester) async {
      Diary.current.value = mixed;
      await pumpAt(tester, const WorkScreen(workId: anime),
          width: 412, scale: 1.0);
      expect(find.text('続きを観た'), findsOneWidget);
      expect(find.text('また観た'), findsNothing);
      expect(find.textContaining('観はじめ 2026年12月10日'), findsOneWidget);
    });

    testWidgets('a work of episodes picked is not counted as seen again',
        (tester) async {
      Diary.current.value = mixed;
      await pumpAt(tester, const EntrySheet(type: diaryViewing, work: null),
          width: 412, scale: 1.0);
      await tester.enterText(find.widgetWithText(TextField, '題名'), '葬送');
      await tester.pumpAndSettle();
      // the kind tells it from a film of the title
      expect(find.text('アニメ · 2023 · 2件'), findsOneWidget);
      await tester.tap(find.text('葬送のフリーレン'));
      await tester.pumpAndSettle();
      expect(find.textContaining('観たことに'), findsNothing);
      expect(find.text('アニメ · 2023'), findsOneWidget);
    });

    testWidgets('of works made at once, the larger ID is the last',
        (tester) async {
      Diary.current.value = DiaryFile([
        _w(_long, 'b', {'kind': 'drama', 'created': '2026-12-21T02:00:00Z'}),
        _w(_spirited, 'a',
            {'kind': 'anime', 'created': '2026-12-21T02:00:00Z'}),
      ], const []);
      await pumpAt(tester, const EntrySheet(type: diaryViewing),
          width: 412, scale: 1.0);
      await tester.enterText(find.widgetWithText(TextField, '題名'), 'c');
      await tester.pumpAndSettle();
      final chosen = tester
          .widgetList<ChoiceChip>(_kindChips)
          .where((chip) => chip.selected);
      expect((chosen.single.label as Text).data, 'ドラマ');
    });

    testWidgets('a kind of a later version made last starts at a movie',
        (tester) async {
      Diary.current.value = DiaryFile([
        _w(_long, 'b', {'kind': 'stage'}),
      ], const []);
      await pumpAt(tester, const EntrySheet(type: diaryViewing),
          width: 412, scale: 1.0);
      await tester.enterText(find.widgetWithText(TextField, '題名'), 'c');
      await tester.pumpAndSettle();
      final chosen = tester
          .widgetList<ChoiceChip>(_kindChips)
          .where((chip) => chip.selected);
      expect((chosen.single.label as Text).data, '映画');
    });
  });

  group('with a database', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() {
      // set up by main()
      snackbarKey = GlobalKey<ScaffoldMessengerState>();
      Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    });

    Future<void> open(WidgetTester tester) async {
      final db = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('yomigoro-diary-ui');
        addTearDown(() => dir.delete(recursive: true));
        return openDatabase(join(dir.path, 'Books.db'),
            version: 1, onOpen: addJaTables);
      });
      addTearDown(() => db!.close());
      Diary.store = DiaryStore(Future.value(db));
    }

    // the database answers in real time, the widgets in fake time
    Future<void> settle(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(done(), isTrue);
      await tester.pumpAndSettle();
    }

    // the diary as the home screen shows it, the button to record on the
    // outer scaffold, where the snack bars push it up
    Future<void> pumpHome(WidgetTester tester) => pumpAt(
          tester,
          const DiaryScreen(),
          fab: Builder(
            builder: (context) => FloatingActionButton(
              onPressed: () => showEntrySheet(context),
            ),
          ),
          width: 360,
          scale: 1.0,
          messenger: snackbarKey,
        );

    Future<void> record(WidgetTester tester, String title,
        {String text = ''}) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '題名'), title);
      if (text.isNotEmpty) {
        await tester.enterText(find.widgetWithText(TextField, '感じたこと'), text);
      }
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await tester.pump();
    }

    testWidgets('a first record makes a work and its entry', (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, 'パーフェクト・デイズ', text: 'トイレの光がきれいだった');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);

      final diary = Diary.current.value;
      expect(diary.works.single['title'], 'パーフェクト・デイズ');
      expect(diary.entries.single['work_id'], diary.works.single['id']);
      expect(diary.entries.single['text'], 'トイレの光がきれいだった');
      expect(diary.entries.single['date'], Diary.today());
      expect(find.textContaining('トイレの光'), findsOneWidget);
    });

    testWidgets('a cover of one\'s own is chosen, undone and taken away',
        (tester) async {
      await open(tester);
      final folder = Directory.systemTemp.createTempSync('own-cover-ui');
      DiaryCovers.ownDirectory = folder;
      final pick = pickCoverPicture;
      addTearDown(() {
        DiaryCovers.ownDirectory = null;
        pickCoverPicture = pick;
        folder.deleteSync(recursive: true);
      });
      final picture = img.encodeJpg(img.Image(width: 20, height: 30));
      final asked = <ImageSource>[];
      pickCoverPicture = (_, source) async {
        asked.add(source);
        return picture;
      };
      final id = Diary.newId(), now = Diary.now();
      unawaited(Diary.save(work: {
        'id': id,
        'kind': 'movie',
        'title': 'ぼくの映画',
        'created': now,
        'updated': now,
      }));
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      await pumpAt(tester, WorkScreen(workId: id),
          width: 360, scale: 1.0, messenger: snackbarKey);
      final file = File('${folder.path}/$id.jpg');
      final add = find.byIcon(Icons.add_a_photo_outlined);
      await settle(tester, () => add.evaluate().isNotEmpty);

      // without a cover, a tap asks for one at once
      final photos = find.text('写真から選ぶ');
      await tester.tap(find.byTooltip('表紙を表示・変更'));
      await settle(tester, () => photos.evaluate().isNotEmpty);
      expect(find.text('この表紙を外す'), findsNothing);
      await tester.tap(photos);
      await settle(tester, () => find.text('表紙を変えました').evaluate().isNotEmpty);
      final chosen = file.readAsBytesSync();
      expect(asked, [ImageSource.gallery]);
      expect(add, findsNothing);

      // with one, it's opened large, and changed from there
      await tester.tap(find.byTooltip('表紙を表示・変更'));
      await tester.pumpAndSettle();
      expect(find.textContaining('提供元'), findsNothing);
      final remove = find.text('この表紙を外す');
      await tester.tap(find.text('表紙を変える'));
      await settle(tester, () => remove.evaluate().isNotEmpty);
      await tester.tap(remove);
      await settle(tester, () => find.text('表紙を外しました').evaluate().isNotEmpty);
      expect(file.existsSync(), isFalse);
      expect(add, findsOneWidget);

      await tester.tap(find.text('元に戻す'));
      await settle(tester, () => add.evaluate().isEmpty);
      expect(file.readAsBytesSync(), chosen);

      // a file that isn't a picture leaves it as it was
      pickCoverPicture = (_, __) async => Uint8List.fromList([1, 2, 3]);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('表紙を変える'));
      final camera = find.text('写真を撮る');
      await settle(tester, () => camera.evaluate().isNotEmpty);
      await tester.tap(camera);
      await settle(tester,
          () => find.textContaining('表紙にできませんでした').evaluate().isNotEmpty);
      expect(file.readAsBytesSync(), chosen);
    });

    group('going on with a series', () {
      final works = [
        _w(_long, '葬送のフリーレン', {'kind': 'anime'}),
        _w(_spirited, 'カルテット', {'kind': 'drama'}),
      ];
      List<Object?> parts(String work) =>
          [for (final entry in Diary.entriesOf(work)) entry['part']];

      Future<void> start(WidgetTester tester) async {
        await open(tester);
        await pumpHome(tester);
        for (final work in works) {
          Diary.save(work: work);
        }
        Diary.save(
            entry: _e(2, _long, {'date': Diary.today(), 'part': '第16話'}));
        Diary.save(
            entry: _e(1, _spirited, {'date': Diary.today(), 'part': '第3話'}));
        await settle(tester, () => find.text('第17話を観た').evaluate().isNotEmpty);
        await settle(tester, () => find.text('第4話を観た').evaluate().isNotEmpty);
      }

      testWidgets('takes one press an episode, which stays where it was',
          (tester) async {
        await start(tester);
        final place = tester.getTopLeft(find.text('第17話を観た'));
        await tester.tap(find.text('第17話を観た'));
        // the same press come twice
        await tester.tap(find.text('第17話を観た'));
        await settle(tester, () => parts(_long).length == 2);
        await tester.pump(const Duration(seconds: 1));
        expect(parts(_long), ['第17話', '第16話']);
        expect(Diary.current.value.entries.first['date'], Diary.today());
        expect(find.text('「葬送のフリーレン」第17話を記録しました'), findsOneWidget);
        expect(tester.getTopLeft(find.text('第18話を観た')).dy, place.dy);
        expect(
            (tester.getTopLeft(find.text('第18話を観た')).dx - place.dx).abs() < 4,
            isTrue);

        await tester.tap(find.text('第18話を観た'));
        await settle(tester, () => parts(_long).length == 3);
        // the last press alone
        await tester.tap(find.byType(SnackBarAction));
        await settle(tester, () => parts(_long).length == 2);
        expect(find.text('第18話を観た'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));

        // the one beside it, the last seen then, doesn't come first
        await tester.ensureVisible(find.text('第4話を観た'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('第4話を観た'));
        await settle(tester, () => parts(_spirited).length == 2);
        expect(tester.getTopLeft(find.text('第18話を観た')).dx,
            lessThan(tester.getTopLeft(find.text('第5話を観た')).dx));
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('of two series, pressed one after the other, logs both',
          (tester) async {
        await start(tester);
        // both buttons are seen
        expect(tester.getBottomRight(find.text('第4話を観た')).dx, lessThan(360));
        await tester.tap(find.text('第17話を観た'));
        await tester.tap(find.text('第4話を観た'));
        await settle(tester,
            () => parts(_long).length == 2 && parts(_spirited).length == 2);
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('offers nothing while the last is of a day ahead',
          (tester) async {
        await start(tester);
        Diary.save(entry: _e(3, _long, {'date': '9999-01-01', 'part': '第17話'}));
        await settle(tester, () => parts(_long).length == 2);
        expect(find.textContaining('第17話を観た'), findsNothing);
        expect(find.text('第18話を観た'), findsNothing);
      });

      testWidgets('does not offer the first of a title there is',
          (tester) async {
        await start(tester);
        await pumpAt(tester, const EntrySheet(type: diaryViewing),
            width: 360, scale: 1.0);
        await tester.enterText(find.widgetWithText(TextField, '題名'), '新しいドラマ');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'ドラマ').first);
        await tester.pump();
        expect(find.widgetWithText(ActionChip, '第1話', skipOffstage: false),
            findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, '題名'), 'カルテット');
        await tester.pumpAndSettle();
        expect(find.widgetWithText(ActionChip, '第1話', skipOffstage: false),
            findsNothing);
      });

      testWidgets('lets the feeling be written of what was logged',
          (tester) async {
        await start(tester);
        await tester.tap(find.text('第17話を観た'));
        await settle(tester, () => parts(_long).length == 2);
        await tester.tap(find.text('感想を書く'));
        await tester.pumpAndSettle();
        expect(find.byType(EntrySheet), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, '感じたこと'), '朝');
        await tester.pump();
        // the finale keeps its number, and nothing is offered after it
        await tester.tap(find.widgetWithText(ActionChip, '最終話'));
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester,
            () => Diary.entriesOf(_long).any((entry) => entry['text'] == '朝'));
        expect(parts(_long), ['第17話（最終話）', '第16話']);
        expect(find.text('第18話を観た'), findsNothing);
        expect(find.text('第4話を観た'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('is on the screen of the work too', (tester) async {
        await start(tester);
        await pumpAt(tester, const WorkScreen(workId: _long),
            width: 360, scale: 1.0, messenger: snackbarKey);
        await tester.tap(find.widgetWithText(FilledButton, '第17話を観た'));
        await settle(tester, () => parts(_long).length == 2);
        expect(find.widgetWithText(FilledButton, '第18話を観た'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('ほかの話を記録'));
        await tester.pumpAndSettle();
        // not filled in unasked
        await tester.tap(find.widgetWithText(ActionChip, '第18話'));
        await tester.pump();
        expect(find.widgetWithText(TextField, '第18話'), findsOneWidget);
      });

      testWidgets('starts from the first episode in the sheet', (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(work: works.first);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await pumpAt(tester, EntrySheet(type: diaryViewing, work: works.first),
            width: 360, scale: 1.0);
        expect(find.widgetWithText(ActionChip, '第1話'), findsOneWidget);
        await pumpAt(
            tester,
            EntrySheet(
                key: UniqueKey(), type: diaryViewing, work: _w(_unseen, '映画')),
            width: 360,
            scale: 1.0);
        expect(find.widgetWithText(ActionChip, '第1話'), findsNothing);
      });
    });

    group('the queue to see', () {
      List<String> wanted() =>
          diaryWanted(Diary.current.value.works, Diary.current.value.entries);

      Future<void> undo(WidgetTester tester, bool Function() done) async {
        await tester.tap(find.byType(SnackBarAction));
        await settle(tester, done);
      }

      testWidgets('takes a title from an empty diary, and lets it be undone',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.text('観たい作品を追加'));
        await tester.pumpAndSettle();
        // only the title is asked for
        expect(find.byType(TextField), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'ルックバック');
        await tester.pump();
        await tester.tap(find.text('「ルックバック」を観たいに追加'));
        await settle(tester, () => wanted().isNotEmpty);
        expect(find.byType(EntrySheet), findsNothing);
        expect(Diary.current.value.entries, isEmpty);
        // shown where it was put
        expect(find.text('観たい 1'), findsOneWidget);
        expect(DiaryScreen.queue.value, isTrue);
        await undo(tester, () => Diary.current.value.works.isEmpty);
        Diary.save(work: _diary.works.last, entry: _e(1, _unseen));
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await tester.tap(find.text('記録'));
        await tester.pumpAndSettle();
      });

      testWidgets('undone, keeps a work changed since', (tester) async {
        await open(tester);
        await pumpHome(tester);
        showWantSheet(tester.element(find.byType(DiaryScreen)));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'ルックバック');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, '観たいに追加'));
        await settle(tester, () => wanted().isNotEmpty);
        Diary.save(work: {
          ...Diary.current.value.works.single,
          'creators': '押山清高',
          'updated': Diary.now(),
        });
        await settle(
            tester, () => Diary.current.value.works.single['creators'] != null);
        await undo(tester, () => wanted().isEmpty);
        expect(Diary.current.value.works.single['creators'], '押山清高');
      });

      testWidgets('asks which of works of one title is wanted', (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(work: _diary.works.first, entry: _diary.entries.first);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        showWantSheet(tester.element(find.byType(DiaryScreen)));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '千と千尋の神隠し');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, '観たいに追加'));
        await tester.pumpAndSettle();
        expect(find.textContaining('どれを観たいに入れますか'), findsOneWidget);
        await tester.tap(find.text('キャンセル'));
        await tester.pumpAndSettle();
        expect(find.byType(EntrySheet), findsOneWidget);
        expect(wanted(), isEmpty);
        await tester.tap(find.widgetWithText(FilledButton, '観たいに追加'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('別の作品として追加'));
        await settle(tester, () => Diary.current.value.works.length == 2);
        expect(wanted(), isNot(contains(_spirited)));
      });

      testWidgets('is left by logging, and back when that is undone',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(work: {..._diary.works.last, 'wanted': Diary.now()});
        await settle(tester, () => wanted().isNotEmpty);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        // the first suggested
        await tester.tap(find.widgetWithText(ActionChip, 'まだ観ていない映画'));
        await tester.pumpAndSettle();
        // it is there already
        expect(find.textContaining('記録せずに'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester, () => Diary.current.value.entries.isNotEmpty);
        expect(wanted(), isEmpty);
        await undo(tester, () => Diary.current.value.entries.isEmpty);
        expect(wanted(), [_unseen]);
      });

      testWidgets('is offered in the sheet to log, till something is written',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        final instead = find.textContaining('記録せずに');
        expect(instead, findsNothing);
        await tester.enterText(find.widgetWithText(TextField, '題名'), 'ルックバック');
        await tester.pump();
        expect(instead, findsOneWidget);
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        final feeling = find.widgetWithText(TextField, '感じたこと');
        await tester.enterText(feeling, '線');
        await tester.pump();
        expect(instead, findsNothing);
        await tester.enterText(feeling, '');
        await tester.pump();
        await tester.tap(instead);
        await settle(tester, () => wanted().isNotEmpty);
        expect(Diary.current.value.entries, isEmpty);
      });

      testWidgets('takes a work seen before, once', (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(work: _diary.works.first, entry: _diary.entries.first);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        for (var i = 0; i < 2; i++) {
          showWantSheet(tester.element(find.byType(DiaryScreen)));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), '千と');
          await tester.pump();
          await tester.tap(find.text('千と千尋の神隠し').last);
          await settle(tester, () => wanted().isNotEmpty);
          expect(find.byType(EntrySheet), findsNothing);
          expect(Diary.current.value.works, hasLength(1));
        }
        expect(find.textContaining('もう観たいに入っています'), findsOneWidget);
      });

      testWidgets('let go of on the screen of a work', (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(work: _diary.works.last);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        Navigator.of(tester.element(find.byType(DiaryScreen))).push(
            MaterialPageRoute(
                builder: (_) => const WorkScreen(workId: _unseen)));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(FilledButton, '観た'), findsOneWidget);
        await tester.tap(find.text('観たいに追加'));
        await settle(tester, () => wanted().isNotEmpty);
        await tester.tap(find.text('観たいから外す'));
        // nothing was written about it, so it goes
        await settle(tester, () => Diary.current.value.works.isEmpty);
        expect(find.byType(WorkScreen), findsNothing);
        await undo(tester, () => wanted().isNotEmpty);
      });
    });

    testWidgets('done on a title picks its work, and saves nothing',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, 'パーフェクト・デイズ');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, '題名'), 'ﾊﾟｰﾌｪｸﾄ ﾃﾞｲｽﾞ');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(find.textContaining('記録すると2回観たことに'), findsOneWidget);
      expect(Diary.current.value.entries, hasLength(1));
    });

    testWidgets('a half typed title is not saved by done', (tester) async {
      await open(tester);
      await pumpHome(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '題名'), 'せん');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(find.text('「せん」を新しい作品として記録'), findsOneWidget);
      expect(find.byType(EntrySheet), findsOneWidget);
      expect(Diary.current.value.works, isEmpty);
    });

    testWidgets('an original title typed is the work it is of', (tester) async {
      await open(tester);
      await pumpHome(tester);
      Diary.save(work: _diary.works.first, entry: _diary.entries[1]);
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      await record(tester, 'spirited away');
      await tester.pumpAndSettle();
      // asked, not made again
      expect(find.text('新しい作品として記録'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, '千と千尋の神隠し'));
      await settle(tester, () => Diary.current.value.entries.length == 2);
      expect(Diary.current.value.works, hasLength(1));
    });

    testWidgets('undoing a first record takes its new work away',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, 'パーフェクト・デイズ');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      await tester.tap(find.text('元に戻す'));
      await settle(tester, () => Diary.current.value.works.isEmpty);
      expect(Diary.current.value.entries, isEmpty);
    });

    testWidgets('undoing a first record keeps the work logged again since',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, 'パーフェクト・デイズ');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      final work = Diary.current.value.works.single;
      // saved while the snack bar to undo the first is shown
      Diary.save(entry: {
        'id': Diary.newId(),
        'work_id': work['id'],
        'type': diaryViewing,
        'date': '2026-12-01',
        'created': Diary.now(),
        'updated': Diary.now(),
      });
      await settle(tester, () => Diary.current.value.entries.length == 2);
      await tester.tap(find.text('元に戻す'));
      await settle(tester, () => Diary.current.value.entries.length == 1);
      expect(Diary.current.value.works.single['id'], work['id']);
      expect(Diary.current.value.entries.single['date'], '2026-12-01');
    });

    testWidgets('going back from the same-title question keeps the sheet',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, 'パーフェクト・デイズ');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);

      // written another way, it's the same title
      await record(tester, 'ぱーふぇくと デイズ');
      await tester.pumpAndSettle();
      expect(find.text('新しい作品として記録'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pumpAndSettle();

      expect(find.text('新しい作品として記録'), findsNothing);
      final save =
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, '保存'));
      expect(save.onPressed, isNotNull);
      expect(Diary.current.value.works, hasLength(1));
      expect(Diary.current.value.entries, hasLength(1));
    });

    testWidgets('a sheet left as it opened closes without asking',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('キャンセル'));
      await tester.pumpAndSettle();
      expect(find.text('変更を破棄しますか？'), findsNothing);
      expect(find.byType(EntrySheet), findsNothing);
    });

    testWidgets('a sheet with a feeling typed asks before closing',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '感じたこと'), '途中');
      await tester.tap(find.byTooltip('キャンセル'));
      await tester.pumpAndSettle();
      expect(find.text('変更を破棄しますか？'), findsOneWidget);
    });

    testWidgets('a new title is logged as the kind chosen', (tester) async {
      await open(tester);
      await pumpHome(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, '題名'), '逃げるは恥だが役に立つ');
      await tester.pumpAndSettle();
      // a movie, when there is nothing made before
      final chosen = tester
          .widgetList<ChoiceChip>(_kindChips)
          .where((chip) => chip.selected);
      expect((chosen.single.label as Text).data, '映画');
      await tester.tap(find.widgetWithText(ChoiceChip, 'ドラマ'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      expect(Diary.current.value.works.single['kind'], 'drama');
    });

    testWidgets('a new work of a title there is of the kind chosen in asking',
        (tester) async {
      await open(tester);
      await pumpHome(tester);
      await record(tester, '鬼滅の刃');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      await record(tester, '鬼滅の刃');
      await tester.pumpAndSettle();
      expect(find.textContaining('同じ題名'), findsWidgets);
      await tester.tap(find.widgetWithText(ChoiceChip, 'アニメ'));
      await tester.pump();
      await tester.tap(find.text('新しい作品として記録'));
      await settle(tester, () => Diary.current.value.works.length == 2);
      expect(Diary.current.value.works.map((work) => work['kind']).toSet(),
          {'movie', 'anime'});
    });

    testWidgets('one there chosen after all is kept from friends too',
        (tester) async {
      await open(tester);
      Diary.shared.value = true;
      addTearDown(() => Diary.shared.value = false);
      await pumpHome(tester);
      await record(tester, '怪物');
      await settle(tester, () => Diary.current.value.works.isNotEmpty);
      expect(Diary.current.value.works.single['private'], isNull);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      final more = find.byType(ExpansionTile, skipOffstage: false);
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      final hide = find.byType(DiaryHiddenSwitch, skipOffstage: false);
      await tester.ensureVisible(hide);
      await tester.pumpAndSettle();
      await tester.tap(hide);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '題名'), '怪物');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await tester.pumpAndSettle();
      await tester.tap(find
          .descendant(
              of: find.byType(AlertDialog), matching: find.byType(ListTile))
          .first);
      await settle(tester, () => Diary.current.value.entries.length == 2);
      expect(Diary.current.value.works.single['private'], isTrue);
    });

    group('editing a work', () {
      Future<void> edit(WidgetTester tester, DiaryRow work) async {
        await open(tester);
        Diary.save(work: work);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await pumpAt(tester, WorkScreen(workId: work['id'] as String),
            width: 412, scale: 1.0);
        await tester.tap(find.byTooltip('作品を編集'));
        await tester.pumpAndSettle();
      }

      Future<void> save(WidgetTester tester) async {
        final before = Diary.current.value;
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester, () => Diary.current.value != before);
      }

      ChoiceChip chosen(WidgetTester tester) => tester
          .widgetList<ChoiceChip>(_kindChips)
          .singleWhere((chip) => chip.selected);

      testWidgets('its kind can be changed', (tester) async {
        await edit(tester, _w(_spirited, '鬼滅の刃'));
        expect((chosen(tester).label as Text).data, '映画');
        await tester.tap(find.widgetWithText(ChoiceChip, 'アニメ'));
        await tester.pump();
        await save(tester);
        expect(Diary.current.value.works.single['kind'], 'anime');
      });

      testWidgets('what was saved is told, and undone', (tester) async {
        await open(tester);
        final work = _w(_spirited, '鬼滅の刃');
        Diary.save(work: work);
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await pumpAt(tester, const WorkScreen(workId: _spirited),
            width: 412, scale: 1.0, messenger: snackbarKey);
        await tester.tap(find.byTooltip('作品を編集'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '題名'), '無限列車編');
        await tester.pump();
        await save(tester);
        expect(find.text('作品の変更を保存しました'), findsOneWidget);
        expect(Diary.current.value.works.single['title'], '無限列車編');
        await tester.tap(find.text('元に戻す'));
        await settle(
            tester, () => Diary.current.value.works.single['title'] == '鬼滅の刃');
        expect(Diary.current.value.works.single, work);
      });

      testWidgets('saving stays above the keyboard', (tester) async {
        await edit(tester, _w(_spirited, '鬼滅の刃'));
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final save = find.widgetWithText(FilledButton, '保存');
        expect(save.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(480));
      });

      testWidgets('a kind changed asks before closing', (tester) async {
        await edit(tester, _w(_spirited, '鬼滅の刃'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'アニメ'));
        await tester.pump();
        await tester.tap(find.byTooltip('キャンセル'));
        await tester.pumpAndSettle();
        expect(find.text('変更を破棄しますか？'), findsOneWidget);
      });

      testWidgets('series of ja.39 is saved as the kind it is shown as',
          (tester) async {
        await edit(
            tester,
            _w(_spirited, '鬼滅の刃', {
              'kind': 'series',
              'external_ids': {'mal': '38000'},
            }));
        expect((chosen(tester).label as Text).data, 'アニメ');
        await tester.enterText(find.widgetWithText(TextField, '公開年'), '2019');
        await save(tester);
        expect(Diary.current.value.works.single['kind'], 'anime');
      });

      testWidgets('a kind of a later version is kept unless changed',
          (tester) async {
        await edit(tester, _w(_spirited, '舞台', {'kind': 'stage'}));
        expect((chosen(tester).label as Text).data, 'そのほか');
        await tester.enterText(find.widgetWithText(TextField, '公開年'), '2019');
        await save(tester);
        expect(Diary.current.value.works.single['kind'], 'stage');
      });
    });

    group('looking up on Wikidata', () {
      late List<Uri> asked;

      setUp(() {
        SharedPreferences.setMockInitialValues({});
        asked = [];
        final sparql =
            File('test/fixtures/wikidata/sparql.json').readAsStringSync();
        DiaryLookup.search = WikidataSearch(
          client: MockClient((request) async {
            asked.add(request.url);
            final body = request.url.host == 'query.wikidata.org'
                ? sparql
                : jsonEncode({
                    'query': {
                      'search': [
                        {'title': 'Q117663112'},
                        {'title': 'Q485983'},
                      ],
                    },
                  });
            return http.Response.bytes(utf8.encode(body), 200);
          }),
        );
        DiaryLookup.enabled.value = true;
        DiaryLookup.isNoticed = true;
      });
      tearDown(() {
        DiaryLookup.enabled.value = false;
        DiaryLookup.search = WikidataSearch();
      });

      Future<void> typeTitle(WidgetTester tester, String title) async {
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '題名'), title);
        // typing pauses
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
      }

      testWidgets('a work found is logged with what Wikidata knows',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'パーフェクトデイズ');
        expect(find.text('Wikidataから'), findsOneWidget);
        expect(find.text('2023 · ヴィム・ヴェンダース'), findsOneWidget);
        // only the title is sent
        expect(asked.first.queryParameters['srsearch'],
            startsWith('パーフェクトデイズ haswbstatement:'));

        await tester.tap(find.text('PERFECT DAYS'));
        await tester.pumpAndSettle();
        // the title is of the work picked, what will be saved under it
        expect(find.textContaining('Wikidataの情報で新しく記録'), findsOneWidget);
        expect(find.textContaining('2023 · ヴィム・ヴェンダース'), findsOneWidget);
        expect(tester.widget<TextField>(find.byType(TextField).first).readOnly,
            isTrue);
        await tester.enterText(find.widgetWithText(TextField, '感じたこと'), '木漏れ日');
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester, () => Diary.current.value.works.isNotEmpty);

        final work = Diary.current.value.works.single;
        expect(work['title'], 'PERFECT DAYS');
        expect(work['title_reading'], 'パーフェクトデイズ');
        expect(work['year'], 2023);
        expect(work['creators'], 'ヴィム・ヴェンダース');
        expect((work['external_ids'] as Map)['wikidata'], 'Q117663112');
        expect(Diary.current.value.entries.single['text'], '木漏れ日');
      });

      testWidgets('wanting a work found, undone, leaves no trace',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        final before = _w(_spirited, 'パーフェクト・デイズ');
        Diary.save(work: before, entry: _e(1, _spirited));
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        showWantSheet(tester.element(find.byType(DiaryScreen)));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'PERFECT DAYS');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('PERFECT DAYS').last);
        await tester.pumpAndSettle();
        // it may be the one of that name in the diary
        await tester.tap(find.widgetWithText(ListTile, 'パーフェクト・デイズ'));
        await settle(
            tester, () => Diary.current.value.works.single['wanted'] != null);
        expect(Diary.current.value.works.single['year'], 2023);
        await tester.tap(find.byType(SnackBarAction));
        await settle(
            tester, () => Diary.current.value.works.single['wanted'] == null);
        expect(Diary.current.value.works.single, before);
      });

      testWidgets('a work found again is the one in the diary', (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(
          work: _w(_spirited, 'パーフェクト・デイズ', {
            'external_ids': {'wikidata': 'Q117663112'},
          }),
          entry: _e(1, _spirited, {'date': '2026-12-01'}),
        );
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await typeTitle(tester, 'PERFECT DAYS');
        // found, it is the work of the diary, as the diary shows it
        expect(find.text('2023 · ヴィム・ヴェンダース'), findsNothing);
        await tester.tap(find.text('パーフェクト・デイズ'));
        await tester.pumpAndSettle();
        expect(find.textContaining('記録すると2回観たことに'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester, () => Diary.current.value.entries.length == 2);
        expect(Diary.current.value.works, hasLength(1));
      });

      testWidgets('a work found that may be one in the diary asks',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(
          work: _w(_spirited, 'パーフェクトデイズ'),
          entry: _e(1, _spirited, {'date': '2026-12-01'}),
        );
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await typeTitle(tester, 'perfect');
        await tester.tap(find.text('2023 · ヴィム・ヴェンダース'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await tester.pumpAndSettle();
        // by the reading Wikidata has for it
        expect(find.textContaining('「PERFECT DAYS」と同じ題名'), findsOneWidget);
        await tester.tap(find.widgetWithText(ListTile, 'パーフェクトデイズ'));
        await settle(tester, () => Diary.current.value.entries.length == 2);
        // and gets what Wikidata knows of it
        final work = Diary.current.value.works.single;
        expect(work['title'], 'パーフェクトデイズ');
        expect(work['year'], 2023);
        expect((work['external_ids'] as Map)['wikidata'], 'Q117663112');
      });

      testWidgets('a work found that is shown from the diary is not again',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        Diary.save(
          work: _w(_spirited, 'パーフェクト・デイズ'),
          entry: _e(1, _spirited, {'date': '2026-12-01'}),
        );
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        await typeTitle(tester, 'パーフェクト');
        expect(find.text('パーフェクト・デイズ'), findsOneWidget);
        expect(find.text('PERFECT DAYS'), findsNothing);
        expect(find.text('Wikidataにはほかに見つかりません'), findsOneWidget);
      });

      testWidgets('what was found for another title goes at once',
          (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'シュレック');
        expect(find.text('シュレック2'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, '題名'), '怪物');
        await tester.pump();
        expect(find.text('シュレック2'), findsNothing);
        expect(find.text('Wikidataで探しています'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('Wikidataから'), findsOneWidget);
      });

      testWidgets('moving the cursor asks nothing again', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'シュレック');
        final count = asked.length;
        tester.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'シュレック',
          selection: TextSelection.collapsed(offset: 2),
        ));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(asked, hasLength(count));
        expect(find.text('シュレック2'), findsOneWidget);
      });

      testWidgets('Wikidata out of reach is said, and saving still works',
          (tester) async {
        DiaryLookup.search = WikidataSearch(
            client: MockClient(
                (_) async => throw const SocketException('offline')));
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'シュレック');
        expect(find.text('Wikidataにつながりません'), findsOneWidget);
        expect(find.text('もう一度試す'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, '保存'));
        await settle(tester, () => Diary.current.value.works.isNotEmpty);
        expect(Diary.current.value.works.single['title'], 'シュレック');
      });

      testWidgets('the first time, what is sent is said before typing',
          (tester) async {
        DiaryLookup.isNoticed = false;
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        expect(find.text('題名を打つと、題名だけをWikidataとWikipediaに送って作品を探します。'),
            findsOneWidget);
        expect(asked, isEmpty);
        await tester.tap(find.widgetWithText(TextButton, '調べない'));
        await tester.pumpAndSettle();
        expect(DiaryLookup.enabled.value, isFalse);
        await tester.enterText(find.widgetWithText(TextField, '題名'), 'シュレック');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(asked, isEmpty);
      });

      testWidgets('a work found can be let go of', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'シュレック');
        final searches = asked.length;
        await tester.tap(find.text('シュレック2'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'シュレック2'), findsOneWidget);
        await tester.tap(find.byTooltip('変更'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'シュレック'), findsOneWidget);
        // what was found is there again, not asked for again
        expect(find.text('シュレック2'), findsOneWidget);
        expect(asked, hasLength(searches));
      });

      testWidgets('what comes late moves nothing above it', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, '題名'), 'しゅれっく');
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Wikidataで探しています'), findsOneWidget);
        final newWork = find.text('「しゅれっく」を新しい作品として記録');
        final save = find.widgetWithText(FilledButton, '保存');
        final status = find.text('Wikidataで探しています');
        final before = [
          tester.getTopLeft(newWork),
          tester.getTopLeft(save),
          tester.getTopLeft(status),
        ];
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('シュレック2'), findsOneWidget);
        expect([
          tester.getTopLeft(newWork),
          tester.getTopLeft(save),
          tester.getTopLeft(find.text('Wikidataから')),
        ], before);
      });

      testWidgets('while a title is chosen, the rest waits', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'しゅれっく');
        expect(find.text('昨日'), findsNothing);
        expect(find.widgetWithText(TextField, '感じたこと'), findsNothing);
        await tester.tap(find.text('「しゅれっく」を新しい作品として記録'));
        await tester.pumpAndSettle();
        expect(find.text('昨日'), findsOneWidget);
        expect(find.text('シュレック2'), findsNothing);
        final feeling = tester.widget<EditableText>(find.descendant(
            of: find.widgetWithText(TextField, '感じたこと'),
            matching: find.byType(EditableText)));
        expect(feeling.focusNode.hasFocus, isTrue);
        // back to the title, the list again
        await tester.tap(find.widgetWithText(TextField, 'しゅれっく'));
        await tester.pumpAndSettle();
        expect(find.text('シュレック2'), findsOneWidget);
      });

      testWidgets('turned off, nothing is sent', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await typeTitle(tester, 'パーフェクトデイズ');
        await tester.tap(find.byTooltip('Wikidataで調べる'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('調べない'));
        await tester.pumpAndSettle();
        expect(find.text('Wikidataから'), findsNothing);
        expect(DiaryLookup.enabled.value, isFalse);

        asked.clear();
        await tester.enterText(find.widgetWithText(TextField, '題名'), 'シュレック');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(asked, isEmpty);
        expect(find.text('シュレック2'), findsNothing);
      });

      testWidgets('Latin being composed is sent', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        tester.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'shrek',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange(start: 0, end: 5),
        ));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(asked, isNotEmpty);
      });

      testWidgets('a title still being composed is not sent', (tester) async {
        await open(tester);
        await pumpHome(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        tester.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'ぱーふぇ',
          selection: TextSelection.collapsed(offset: 4),
          composing: TextRange(start: 0, end: 4),
        ));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(asked, isEmpty);
      });
    });
  });
}
