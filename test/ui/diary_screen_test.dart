import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/database/ja_columns.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/main.dart' show snackbarKey;
import 'package:openreads/ui/diary_screen/diary_screen.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';
import 'package:path/path.dart';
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

// the list, not the horizontal scrollable of a text field
final _list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down);

void main() {
  setUpAll(setUpUi);
  setUp(() => Diary.current.value = _diary);
  tearDown(
      () => Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]));

  forEachSize('the timeline fits', (tester, width, scale) async {
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    expect(find.textContaining('湯屋の階段'), findsOneWidget);
  });

  forEachSize('the works fit', (tester, width, scale) async {
    await pumpAt(tester, const DiaryScreen(), width: width, scale: scale);
    await tester.tap(find.text('作品'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(find.text('まだ観ていない映画'), 200,
        scrollable: _list);
    expect(find.text('まだ観ていない映画'), findsOneWidget);
    // back to the timeline for the next test
    await tester.tap(find.text('記録'));
    await tester.pump(const Duration(milliseconds: 500));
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
        await tester.pump();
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
  });
}
