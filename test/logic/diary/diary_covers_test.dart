import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/resources/cover_finder.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Finder extends CoverFinder {
  FoundCover? answer;
  bool down = false;
  Completer<void>? hold;
  final asked = <String>[];
  final keys = <String>[];

  @override
  Future<FoundCover?> find(String item, String kind, Map<Object?, Object?> ids,
      {String tmdbKey = ''}) async {
    asked.add(item);
    keys.add(tmdbKey);
    await hold?.future;
    if (down) throw StateError('down');
    return answer;
  }
}

FoundCover _cover(String source, [String image = 'image']) => FoundCover(
    source, 'https://example.com/1', Uint8List.fromList(utf8.encode(image)));

Map<String, Object?> _work([String? item = 'Q1']) => {
      'id': 'a',
      'kind': 'movie',
      'title': '怪物',
      if (item != null) 'external_ids': {'wikidata': item},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _Finder finder;
  var now = DateTime.utc(2026, 12, 22);

  // what is remembered goes, what is in the cache stays, as when the app
  // starts again
  void restart() => DiaryCovers.directory = directory;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    now = DateTime.utc(2026, 12, 22);
    directory = Directory.systemTemp.createTempSync('diary_covers');
    finder = _Finder();
    DiaryCovers.finder = finder;
    DiaryCovers.clock = () => now;
    DiaryCovers.enabled.value = true;
    DiaryCovers.ownKey.value = '';
    restart();
  });
  tearDown(() {
    DiaryCovers.enabled.value = null;
    DiaryCovers.ownKey.value = '';
    DiaryCovers.directory = null;
    directory.deleteSync(recursive: true);
  });

  test('nothing is asked before the user says so, or when they said no',
      () async {
    finder.answer = _cover(coverTvmaze);
    for (final choice in [null, false]) {
      DiaryCovers.enabled.value = choice;
      expect(await DiaryCovers.of(_work()), isNull);
    }
    expect(finder.asked, isEmpty);
  });

  test('a work typed by hand is not looked for', () async {
    expect(await DiaryCovers.of(_work(null)), isNull);
    expect(finder.asked, isEmpty);
  });

  test('found once, then from the cache', () async {
    finder.answer = _cover(coverTvmaze, 'poster');
    final cover = await DiaryCovers.of(_work());
    expect(cover!.file.readAsStringSync(), 'poster');
    expect(DiaryCovers.known(_work()), same(cover));
    restart();
    expect((await DiaryCovers.of(_work()))!.source, coverTvmaze);
    expect(finder.asked, ['Q1']);
  });

  test('asked at once, found once', () async {
    finder.answer = _cover(coverTvmaze);
    await Future.wait([DiaryCovers.of(_work()), DiaryCovers.of(_work())]);
    expect(finder.asked, ['Q1']);
  });

  test('none is remembered for two weeks', () async {
    expect(await DiaryCovers.of(_work()), isNull);
    now = now.add(const Duration(days: 13));
    restart();
    expect(await DiaryCovers.of(_work()), isNull);
    expect(finder.asked, hasLength(1));
    now = now.add(const Duration(days: 2));
    restart();
    await DiaryCovers.of(_work());
    expect(finder.asked, hasLength(2));
  });

  test('out of reach is tried again after a minute', () async {
    finder.down = true;
    expect(await DiaryCovers.of(_work()), isNull);
    expect(await DiaryCovers.of(_work()), isNull);
    expect(finder.asked, hasLength(1));
    finder
      ..down = false
      ..answer = _cover(coverTvmaze);
    now = now.add(const Duration(minutes: 1));
    expect(await DiaryCovers.of(_work()), isNotNull);
  });

  test('of TMDB, asked again after five months, gone by six', () async {
    finder.answer = _cover(coverTmdb, 'old');
    await DiaryCovers.of(_work());
    finder.down = true;
    now = now.add(const Duration(days: 151));
    restart();
    // out of reach, the one kept is still shown
    expect((await DiaryCovers.of(_work()))!.file.readAsStringSync(), 'old');
    expect(finder.asked, hasLength(2));
    now = now.add(const Duration(days: 30));
    restart();
    expect(await DiaryCovers.of(_work()), isNull);
    expect(directory.listSync(), isEmpty);
  });

  test('of TVmaze, kept', () async {
    finder.answer = _cover(coverTvmaze);
    await DiaryCovers.of(_work());
    now = now.add(const Duration(days: 400));
    restart();
    expect(await DiaryCovers.of(_work()), isNotNull);
    expect(finder.asked, hasLength(1));
  });

  test('turned off, those waiting are not asked for', () async {
    finder
      ..hold = Completer()
      ..answer = _cover(coverTvmaze);
    final all = Future.wait(
        [for (var i = 1; i <= 6; i++) DiaryCovers.of(_work('Q$i'))]);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(finder.asked, hasLength(3));
    DiaryCovers.enabled.value = false;
    finder.hold!.complete();
    expect(await all, everyElement(isNull));
    expect(finder.asked, hasLength(3));
  });

  test('of friends only while that is allowed, those waiting too', () async {
    Map<String, Object?> theirs(String item) =>
        {..._work(item), DiaryCovers.ofFriend: true};
    addTearDown(() => DiaryCovers.friends.value = null);
    finder.answer = _cover(coverTvmaze);
    for (final choice in [null, false]) {
      DiaryCovers.friends.value = choice;
      expect(await DiaryCovers.of(theirs('Q1')), isNull);
    }
    expect(finder.asked, isEmpty);
    DiaryCovers.friends.value = true;
    finder.hold = Completer<void>();
    final all = [
      for (var i = 1; i <= 6; i++) DiaryCovers.of(theirs('Q$i')),
      DiaryCovers.of(_work('Q7')),
    ];
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(finder.asked, hasLength(3));
    await DiaryCovers.setFriends(false);
    finder.hold!.complete();
    final covers = await Future.wait(all);
    // mine still is
    expect(finder.asked, hasLength(4));
    expect(finder.asked.last, 'Q7');
    expect(covers.last, isNotNull);
    expect(DiaryCovers.known(theirs('Q7')), isNull);
  });

  test('an answer without the key given meanwhile does not count', () async {
    finder.hold = Completer();
    final before = DiaryCovers.of(_work());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await DiaryCovers.setOwnKey('key');
    finder.hold!.complete();
    expect(await before, isNull);
    finder.answer = _cover(coverTmdb);
    expect((await DiaryCovers.of(_work()))!.source, coverTmdb);
  });

  test('a cache the phone emptied is filled again', () async {
    finder.answer = _cover(coverTvmaze);
    final cover = await DiaryCovers.of(_work());
    for (final file in directory.listSync()) {
      file.deleteSync();
    }
    expect(await DiaryCovers.of(_work()), isNot(same(cover)));
    expect(finder.asked, hasLength(2));
  });

  test('a key of my own looks again where there was none', () async {
    await DiaryCovers.of(_work());
    await DiaryCovers.setOwnKey(' key ');
    finder.answer = _cover(coverTmdb);
    expect((await DiaryCovers.of(_work()))!.source, coverTmdb);
    expect(finder.keys, ['', 'key']);
  });
}
