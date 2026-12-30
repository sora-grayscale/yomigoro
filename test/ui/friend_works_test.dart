import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/database/ja_columns.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/main.dart' show snackbarKey;
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';
import 'package:openreads/ui/friends_screen/share_card_dialog.dart';
import 'package:openreads/ui/friends_screen/share_settings_screen.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'harness.dart';

const _name = '二十文字くらいのとても長い名前の友達さん';
const _id = '00000000-0000-4000-8000-000000000001';

DiaryRow _w(String id, String title, [Map<String, Object?> more = const {}]) =>
    {
      'id': id,
      'kind': 'movie',
      'title': title,
      'year': 2023,
      'created': '2026-12-01T00:00:00Z',
      'updated': '2026-12-01T00:00:00Z',
      ...more,
    };

const _works = [
  SharedWork(title: '怪物', kind: 'movie', year: 2023, wanted: true),
  SharedWork(
      title: 'とても長い題名の映画を友達が観たいと言っているときの表示を確かめる題名',
      kind: 'movie',
      year: 2021,
      wikidata: 'Q2',
      wanted: true),
  SharedWork(
      title: '葬送のフリーレン',
      kind: 'anime',
      year: 2023,
      viewed: true,
      date: '2026-12-10',
      rating: 45),
];

void main() {
  setUpAll(setUpUi);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DiaryCovers.friends.value = null;
    Diary.current.value = DiaryFile([
      _w(_id, '怪物', {'wanted': '2026-12-02T00:00:00Z'}),
    ], const []);
  });
  tearDown(() {
    Diary.current.value = const DiaryFile(<DiaryRow>[], <DiaryRow>[]);
    Diary.shared.value = false;
    DiaryCovers.enabled.value = false;
  });

  forEachSize('the works as a list tell their kinds too',
      (tester, width, scale) async {
    await pumpAt(
        tester, const FriendWorks(name: _name, works: _works, list: true),
        width: width, scale: scale, height: 6000);
    expect(find.byType(FriendWorkTile), findsNothing);
    expect(find.textContaining('映画'), findsWidgets);
    for (final work in _works) {
      expect(find.text(work.title), findsWidgets);
    }
  });

  forEachSize('the works of a friend fit', (tester, width, scale) async {
    await pumpAt(tester, const FriendWorks(name: _name, works: _works),
        width: width, scale: scale, height: 2400);
    expect(find.text('一緒に観たい'), findsOneWidget);
    expect(find.byType(FriendWorkTile), findsNWidgets(3));
    expect(find.text('★4.5'), findsOneWidget);
    await tester.tap(find.byType(FriendWorkTile).at(1));
    await tester.pumpAndSettle();
    expect(find.text('観たいに追加'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.text('観たいに追加'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FriendWorkTile).first);
    await tester.pumpAndSettle();
    expect(find.text('観たいに入っています'), findsOneWidget);
    expect(find.text('自分の記録を開く'), findsOneWidget);
  });

  testWidgets('nothing of a friend is looked for till it was allowed',
      (tester) async {
    DiaryCovers.enabled.value = true;
    DiaryCovers.loaded.value = true;
    Object? item() => tester
        .widget<DiaryCoverImage>(find.descendant(
            of: find.byType(FriendWorkTile).at(1),
            matching: find.byType(DiaryCoverImage)))
        .work['external_ids'];
    await pumpAt(tester, const FriendWorks(name: _name, works: _works),
        width: 412, scale: 1, height: 1600);
    expect(find.text('友達の作品もポスターで表示しますか？'), findsOneWidget);
    expect(item(), isNull);
    // mine has no item: what the card says is not taken for it
    await pumpAt(
        tester,
        FriendPoster(
            work: const SharedWork(
                title: '怪物', kind: 'movie', year: 2023, wikidata: 'Q9'),
            width: 100,
            mine: _w(_id, '怪物')),
        width: 412,
        scale: 1);
    expect(
        tester
            .widget<DiaryCoverImage>(find.byType(DiaryCoverImage))
            .work['external_ids'],
        isNull);
    await pumpAt(tester, const FriendWorks(name: _name, works: _works),
        width: 412, scale: 1, height: 1600);
    await tester.tap(find.text('表示しない'));
    await tester.pumpAndSettle();
    expect(find.text('友達の作品もポスターで表示しますか？'), findsNothing);
    expect(item(), isNull);
  });

  forEachSize('choosing what to share fits', (tester, width, scale) async {
    final cubit = FriendsCubit()..setScope(const ShareScope());
    addTearDown(cubit.close);
    Diary.current.value = DiaryFile([
      ...Diary.current.value.works,
      _w('${_id.substring(0, 35)}2', '隠した', {'private': true}),
    ], const []);
    await pumpAt(tester, ShareSettingsScreen(cubit: cubit, books: const []),
        width: width, scale: scale, height: 2600);
    // off at first, and what is hidden is not counted
    expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .any((e) => e.value),
        isFalse);
    expect(find.text('作品ごとに選ぶ'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, '観たい作品'));
    await tester.pumpAndSettle();
    expect(cubit.state.scope.wantedWorks, isTrue);
    expect(cubit.state.scope.seenWorks, isFalse);
    expect(find.text('すべて見せています'), findsOneWidget);
    // kept once it is typed, and a card is never of no one
    cubit.setMyName('前');
    for (final name in ['私', ' ']) {
      await tester.enterText(find.byType(TextField), name);
      expect(cubit.state.myName, name == '私' ? '前' : '私');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(cubit.state.myName, '私');
    }
    expect(find.text('私'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(Diary.shared.value, isTrue);
    // kept, and off for one that never chose
    expect(
        cubit.fromJson(cubit.toJson(cubit.state)!)!.scope.wantedWorks, isTrue);
    expect(
        cubit
            .fromJson({
              'scope': {'wanted': true}
            })!
            .scope
            .works,
        isFalse);
  });

  test('what is not of interest can be told again', () {
    final cubit = FriendsCubit();
    addTearDown(cubit.close);
    cubit
      ..hide(['a', 'b'])
      ..hide(['c'])
      ..unhide(['c']);
    expect(cubit.state.hidden, {'a', 'b'});
  });

  testWidgets('the days in a row are off until chosen, and kept',
      (tester) async {
    final cubit = FriendsCubit()..setScope(const ShareScope());
    addTearDown(cubit.close);
    await pumpAt(tester, ShareSettingsScreen(cubit: cubit, books: const []),
        width: 360, scale: 1, height: 2600);
    final row = find.widgetWithText(SwitchListTile, 'つづいている日数');
    expect(tester.widget<SwitchListTile>(row).value, isFalse);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(cubit.state.scope, const ShareScope(streak: true));
    expect(cubit.fromJson(cubit.toJson(cubit.state)!)!.scope.streak, isTrue);
    expect(
        cubit.fromJson({'scope': <String, dynamic>{}})!.scope.streak, isFalse);
  });

  forEachSize('sending tells what goes', (tester, width, scale) async {
    final cubit = FriendsCubit()
      ..setMyName('私')
      ..setScope(const ShareScope());
    addTearDown(cubit.close);
    await pumpAt(tester, ShareCardDialog(cubit: cubit, books: const []),
        width: width, scale: scale, height: 700);
    expect(find.text('0冊', skipOffstage: false), findsOneWidget);
    expect(find.text('共有しない', skipOffstage: false), findsOneWidget);
    cubit.setScope(const ShareScope(wantedWorks: true));
    // the works changed in the settings show at once
    Diary.current.value = DiaryFile([
      for (var i = 1; i < 4; i++)
        _w('${_id.substring(0, 35)}$i', '作品$i',
            {'wanted': '2026-12-02T00:00:00Z', if (i == 1) 'private': true}),
    ], const []);
    await tester.pumpAndSettle();
    expect(find.text('2作品', skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a big card is looked through at once', () {
    final diary = DiaryFile([
      for (var i = 0; i < 5000; i++) _w('$i', '作品$i'),
    ], const []);
    final watch = Stopwatch()..start();
    final mine = MyWorks(diary);
    for (var i = 0; i < 2000; i++) {
      expect(mine.like(SharedWork(title: 'ほか$i', kind: 'movie', year: 2023)),
          isNull);
    }
    expect(mine.like(const SharedWork(title: '作品7', kind: 'movie', year: 2023)),
        isNotNull);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  group('with a database', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
    });

    testWidgets('a work of a friend goes in the queue, and out undone',
        (tester) async {
      final db = await tester.runAsync(() async {
        final folder = await Directory.systemTemp.createTemp('friend-works');
        addTearDown(() => folder.delete(recursive: true));
        return openDatabase(join(folder.path, 'Books.db'),
            version: 1, onOpen: addJaTables);
      });
      addTearDown(() => db!.close());
      Diary.store = DiaryStore(Future.value(db));

      // the database answers in real time, the widgets in fake time
      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(done(), isTrue);
      }

      // set up by main()
      snackbarKey = GlobalKey<ScaffoldMessengerState>();
      await tester.runAsync(Diary.load);
      await pumpAt(tester, const FriendWorks(name: _name, works: _works),
          width: 412, scale: 1, height: 1600, messenger: snackbarKey);
      expect(find.text('一緒に観たい'), findsNothing);
      await tester.tap(find.byType(FriendWorkTile).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('観たいに追加'));
      await settle(() => Diary.current.value.works.isNotEmpty);
      final work = Diary.current.value.works.single;
      expect(work['external_ids'], {'wikidata': 'Q2'});
      expect(work['year'], 2021);
      expect(find.text('一緒に観たい'), findsOneWidget);
      await tester.tap(find.byType(SnackBarAction));
      await settle(() => Diary.current.value.works.isEmpty);
    });

    testWidgets('a work turned off is kept from friends, and on again',
        (tester) async {
      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(done(), isTrue);
      }

      snackbarKey = GlobalKey<ScaffoldMessengerState>();
      final db = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('yomigoro-share');
        addTearDown(() => dir.delete(recursive: true));
        return openDatabase(join(dir.path, 'Books.db'),
            version: 1, onOpen: addJaTables);
      });
      addTearDown(() => db!.close());
      Diary.store = DiaryStore(Future.value(db));
      final now = Diary.now();
      for (var i = 1; i <= 13; i++) {
        unawaited(Diary.save(
            work: _w(
                '00000000-0000-4000-8000-0000000001${'$i'.padLeft(2, '0')}',
                '作品$i',
                {'wanted': now})));
        await settle(() => Diary.current.value.works.length == i);
      }
      await pumpAt(
          tester, const ShareWorksScreen(scope: ShareScope(wantedWorks: true)),
          width: 360, scale: 1, height: 1400, messenger: snackbarKey);
      await tester.enterText(find.byType(TextField), '作品13');
      await tester.pumpAndSettle();
      final tile = find.byType(SwitchListTile);
      expect(tile, findsOneWidget);
      Object? hidden() => Diary.current.value.works
          .singleWhere((work) => work['title'] == '作品13')['private'];
      await tester.tap(tile);
      await settle(() => hidden() == true);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      await tester.tap(tile);
      await settle(() => hidden() == null);
    });
  });
}
