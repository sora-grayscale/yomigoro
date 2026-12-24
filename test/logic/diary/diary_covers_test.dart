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
  FoundOverview? about;
  int askedAbout = 0;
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

  @override
  Future<FoundOverview?> overview(List<String> paths,
      {required String tmdbKey}) async {
    askedAbout++;
    if (down) throw StateError('down');
    return about;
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

  late Directory ownDirectory;

  // what is remembered goes, what is in the cache stays, as when the app
  // starts again
  void restart() {
    DiaryCovers.directory = directory;
    DiaryCovers.ownDirectory = ownDirectory;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    now = DateTime.utc(2026, 12, 22);
    directory = Directory.systemTemp.createTempSync('diary_covers');
    ownDirectory = Directory.systemTemp.createTempSync('diary_covers_own');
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
    DiaryCovers.ownDirectory = null;
    directory.deleteSync(recursive: true);
    ownDirectory.deleteSync(recursive: true);
  });

  group('own covers', () {
    test('shown before anything is looked for, even with covers off', () async {
      finder.answer = _cover(coverTvmaze);
      await DiaryCovers.setOwn('a', utf8.encode('mine'));
      for (final choice in [null, false, true]) {
        DiaryCovers.enabled.value = choice;
        final cover = await DiaryCovers.of(_work());
        expect(cover!.source, coverOwn);
        expect(cover.file.readAsStringSync(), 'mine');
        expect(DiaryCovers.known(_work()), isNotNull);
      }
      expect(finder.asked, isEmpty);
    });

    test('kept when the app starts again, found again when not there',
        () async {
      await DiaryCovers.setOwn('a', utf8.encode('mine'));
      restart();
      expect(DiaryCovers.known(_work()), isNull);
      expect((await DiaryCovers.of(_work()))!.source, coverOwn);
      expect((await DiaryCovers.of({..._work(), 'id': 'b'})), isNull);
    });

    test('a replaced one is read anew', () async {
      await DiaryCovers.setOwn('a', utf8.encode('one'));
      final rounds = DiaryCovers.round.value;
      await DiaryCovers.setOwn('a', utf8.encode('two'));
      expect((await DiaryCovers.of(_work()))!.file.readAsStringSync(), 'two');
      expect(DiaryCovers.round.value, rounds + 1);
    });

    test('put aside with a deleted work, back with it, gone after a start',
        () async {
      await DiaryCovers.setOwn('a', utf8.encode('mine'));
      await DiaryCovers.deleteOwn('a');
      expect(await DiaryCovers.of(_work()), isNull);
      expect(await DiaryCovers.ownFiles(), isEmpty);
      await DiaryCovers.restoreOwn('a');
      expect((await DiaryCovers.of(_work()))!.source, coverOwn);
      await DiaryCovers.deleteOwn('a');
      restart();
      // as load() does when the app starts
      await DiaryCovers.sweepOwn();
      expect(ownDirectory.listSync(), isEmpty);
    });

    test('replaced by those of a backup, listed for one', () async {
      await DiaryCovers.setOwn('a', utf8.encode('mine'));
      await DiaryCovers.setOwn('b', utf8.encode('other'));
      await DiaryCovers.replaceOwn({'c': utf8.encode('restored')});
      final files = await DiaryCovers.ownFiles();
      expect(files.keys, ['c']);
      expect(files['c']!.readAsStringSync(), 'restored');
      expect(await DiaryCovers.of(_work()), isNull);
      expect((await DiaryCovers.of({..._work(), 'id': 'c'}))!.source, coverOwn);
    });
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

  group('what a work is about', () {
    setUp(() => DiaryCovers.ownKey.value = 'k');

    Map<String, Object?> film({String number = '1'}) => {
          ..._work(),
          'external_ids': {'wikidata': 'Q1', 'tmdb_movie': number},
        };

    test('of its number, and not asked with a cover of my own', () async {
      expect(await DiaryCovers.overviewOf(film()), isNull);
      finder.about = const FoundOverview('あらすじ', 'https://example.com/1');
      // the first is known to have none, another number may have one
      expect(await DiaryCovers.overviewOf(film()), isNull);
      expect(await DiaryCovers.overviewOf(film(number: '2')), isNotNull);
      expect(await DiaryCovers.overviewOf(_work()), isNull);
      expect(finder.askedAbout, 2);
      await DiaryCovers.setOwn('a', [1]);
      expect(await DiaryCovers.overviewOf(film(number: '3')), isNull);
      expect(finder.askedAbout, 2);
    });

    test('found once, asked again after five months, gone by six', () async {
      finder.about = const FoundOverview('あらすじ', 'https://example.com/1');
      expect((await DiaryCovers.overviewOf(film()))!.text, 'あらすじ');
      restart();
      expect((await DiaryCovers.overviewOf(film()))!.page,
          'https://example.com/1');
      expect(finder.askedAbout, 1);

      finder.down = true;
      now = now.add(const Duration(days: 151));
      restart();
      expect((await DiaryCovers.overviewOf(film()))!.text, 'あらすじ');
      expect(finder.askedAbout, 2);
      now = now.add(const Duration(days: 30));
      restart();
      expect(await DiaryCovers.overviewOf(film()), isNull);
    });

    test('none is remembered for two weeks', () async {
      expect(await DiaryCovers.overviewOf(film()), isNull);
      restart();
      expect(await DiaryCovers.overviewOf(film()), isNull);
      expect(finder.askedAbout, 1);
      now = now.add(const Duration(days: 15));
      restart();
      await DiaryCovers.overviewOf(film());
      expect(finder.askedAbout, 2);
    });

    test('not asked while covers are off, nor without a key', () async {
      DiaryCovers.enabled.value = false;
      expect(await DiaryCovers.overviewOf(film()), isNull);
      DiaryCovers.enabled.value = true;
      DiaryCovers.ownKey.value = '';
      expect(await DiaryCovers.overviewOf(film()), isNull);
      expect(finder.askedAbout, 0);
    });
  });
}
