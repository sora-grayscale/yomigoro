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
    await pumpAt(
        tester,
        ShareCardDialog(
            cubit: cubit,
            books: const [],
            diary: Diary.current.value,
            automatic: true),
        width: width,
        scale: scale,
        height: 700);
    // off at first
    expect(cubit.state.scope.works, isFalse);
    expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .any((e) => e.value),
        isFalse);
    expect(find.text('「友達に見せない」作品：1', skipOffstage: false), findsOneWidget);
    await tester.enterText(find.byType(TextField), '私');
    await tester.pumpAndSettle();
    final wanted = find.text('観たい作品（1作品）', skipOffstage: false);
    await tester.ensureVisible(wanted);
    await tester.pumpAndSettle();
    await tester.tap(wanted);
    await tester.pumpAndSettle();
    // nothing is kept till it is said
    expect(cubit.state.scope.works, isFalse);
    await tester.tap(find.text('保存だけする'));
    await tester.pumpAndSettle();
    expect(cubit.state.scope.wantedWorks, isTrue);
    expect(cubit.state.scope.seenWorks, isFalse);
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
  });
}
