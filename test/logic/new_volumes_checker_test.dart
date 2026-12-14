import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/ja/new_volumes_checker.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _book(String title, String author, {int day = 1, String? isbn}) => Book(
      title: title,
      author: author,
      status: BookStatus.read,
      isbn: isbn,
      readings: [],
      dateAdded: DateTime(2026, 1, day),
      dateModified: DateTime(2026),
    );

List<Book> _series(String name, String author, int latest, {int day = 1}) => [
      for (var v = latest - 1; v <= latest; v++)
        _book('$name $v', author, day: day),
    ];

class _FakeNDL extends NDLSearchService {
  _FakeNDL(this.answers);

  // by title: the books found, null when NDL Search can't be reached
  final Map<String, List<NDLSearchResult>?> answers;
  final asked = <String>[];

  @override
  Future<List<NDLSearchResult>?> searchSince({
    required String title,
    required String creator,
    String? from,
    int count = 100,
    int maxPages = 2,
  }) async {
    asked.add(title);
    return answers.containsKey(title) ? answers[title] : const [];
  }
}

NDLSearchResult _found(String title, String volume, String author,
        {String? isbn, String? date}) =>
    NDLSearchResult(
      title: title,
      subtitle: volume,
      authors: [author],
      isbn: isbn,
      publicationDate: date,
    );

void main() {
  final checker = NewVolumesChecker.instance;
  var now = DateTime(2026, 12, 14, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    checker.reset();
    now = DateTime(2026, 12, 14, 12);
    checker.clock = () => now;
  });

  test('a volume found is kept on the phone and shown until it is added',
      () async {
    final library = _series('鬼滅の刃', '吾峠呼世晴', 2);
    checker.service = () => _FakeNDL({
          '鬼滅の刃': [
            _found('鬼滅の刃', '巻3', '吾峠呼世晴', isbn: '9784088807232'),
          ],
        });
    await checker.check(Future.value(library));
    expect(checker.found.single.volume, 3);
    expect(checker.visible(library).single.isbn, '9784088807232');
    expect(checker.lastChecked, now);

    // read again as the app starts
    checker.reset();
    await checker.load();
    expect(checker.found.single.isbn, '9784088807232');
    expect(checker.lastChecked, now);

    // added as wanted: not shown any more
    final added = [
      ...library,
      _book('鬼滅の刃 3', '吾峠呼世晴', isbn: '9784088807232')..tags = 'ほしい',
    ];
    expect(checker.visible(added), isEmpty);
  });

  test('a series that fails is left for next time, behind the others',
      () async {
    final library = [
      ..._series('鬼滅の刃', '吾峠呼世晴', 2, day: 3),
      ..._series('葬送のフリーレン', '山田鐘人', 2, day: 2),
      ..._series('ダンジョン飯', '九井諒子', 2, day: 1),
    ];
    // one that fails doesn't stop the others
    final first = _FakeNDL({
      '鬼滅の刃': [_found('鬼滅の刃', '巻3', '吾峠呼世晴')],
      '葬送のフリーレン': null,
    });
    checker.service = () => first;
    await checker.check(Future.value(library));
    expect(first.asked, ['鬼滅の刃', '葬送のフリーレン', 'ダンジョン飯']);
    expect(checker.failed, 1);
    expect(checker.stopped, isFalse);
    expect(checker.found.single.title, '鬼滅の刃');
    expect(checker.lastChecked, now);
    expect(checker.due(library), 1);

    // only the one not checked is asked for again
    now = now.add(const Duration(hours: 1));
    final again = _FakeNDL({});
    checker.service = () => again;
    await checker.check(Future.value(library));
    expect(again.asked, ['葬送のフリーレン']);
    expect(checker.failed, 0);
    expect(checker.due(library), 0);
    expect(checker.found.single.title, '鬼滅の刃');
  });

  test('two that always fail stop a check but not the next one', () async {
    final library = [
      ..._series('鬼滅の刃', '吾峠呼世晴', 2, day: 3),
      ..._series('葬送のフリーレン', '山田鐘人', 2, day: 2),
      ..._series('ダンジョン飯', '九井諒子', 2, day: 1),
    ];
    final failing = {'鬼滅の刃': null, '葬送のフリーレン': null};
    final first = _FakeNDL(failing);
    checker.service = () => first;
    await checker.check(Future.value(library));
    expect(first.asked, ['鬼滅の刃', '葬送のフリーレン']);
    expect(checker.stopped, isTrue);
    expect(checker.lastChecked, isNull);

    now = now.add(const Duration(minutes: 5));
    final second = _FakeNDL(failing);
    checker.service = () => second;
    await checker.check(Future.value(library));
    // the one never asked for goes first
    expect(second.asked, ['ダンジョン飯', '鬼滅の刃', '葬送のフリーレン']);
    expect(checker.stopped, isTrue);
    expect(checker.lastChecked, now);
  });

  test('a hidden volume is not found again, the one after it is', () async {
    final library = _series('鬼滅の刃', '吾峠呼世晴', 2);
    final answers = [
      _found('鬼滅の刃', '巻3', '吾峠呼世晴', isbn: '9784088807232'),
      _found('鬼滅の刃', '巻4', '吾峠呼世晴', isbn: '9784088807584'),
      // the same volume 3 again, another record without an ISBN
      _found('鬼滅の刃', '巻3', '吾峠呼世晴'),
    ];
    checker.service = () => _FakeNDL({'鬼滅の刃': answers});
    await checker.check(Future.value(library));
    final third = checker.found.single;
    await checker.hide(third);
    expect(checker.found, isEmpty);
    expect(checker.hiddenCount, 1);
    // checked again at once, for the volume after it
    expect(checker.due(library), 1);

    await checker.check(Future.value(library));
    expect(checker.found.single.volume, 4);

    // shown again: the next volume is the third again
    await checker.hide(third, hidden: false);
    expect(checker.found.single.volume, 3);

    // after a restart, all shown again
    await checker.hide(checker.found.single);
    checker.reset();
    await checker.load();
    expect(checker.hiddenCount, 1);
    await checker.showHidden();
    expect(checker.hiddenCount, 0);
    await checker.check(Future.value(library));
    expect(checker.found.single.volume, 3);
  });

  test('a volume owned under another title is not the next one', () async {
    final library = [
      ..._series('鬼滅の刃', '吾峠呼世晴', 2),
      _book('鬼滅ノ刃 第三巻', '吾峠呼世晴', isbn: '978-4-08-880723-2'),
    ];
    checker.service = () => _FakeNDL({
          '鬼滅の刃': [
            _found('鬼滅の刃', '巻3', '吾峠呼世晴', isbn: '9784088807232'),
            _found('鬼滅の刃', '巻4', '吾峠呼世晴', isbn: '9784088807584'),
          ],
        });
    await checker.check(Future.value(library));
    expect(checker.found.single.volume, 4);
  });

  test('a volume is upcoming until its day or month', () {
    FoundVolume at(String date) => FoundVolume(
          seriesKey: 'k',
          volume: 3,
          title: '鬼滅の刃',
          publicationDate: date,
        );
    expect(at('2026-12-15').isUpcoming(DateTime(2026, 12, 14, 23)), isTrue);
    expect(at('2026-12-15').isUpcoming(DateTime(2026, 12, 15)), isFalse);
    expect(at('2027-01').isUpcoming(DateTime(2026, 12, 14)), isTrue);
    expect(at('2026-12').isUpcoming(DateTime(2026, 12, 14)), isFalse);
    expect(at('2027-02-31').isUpcoming(DateTime(2026, 12, 14)), isFalse);
    expect(at('2027-01-05 頃').isUpcoming(DateTime(2026, 12, 14)), isFalse);
    final volume = at('2026-12-15');
    expect(FoundVolume.fromJSON(volume.toJSON())?.ids, volume.ids);
  });

  test('a time that cannot be read loses nothing else', () async {
    SharedPreferences.setMockInitialValues({
      'new_volumes': '{"checked":{"a":99999999999999999},'
          '"found":[{"series":"a","volume":3,"title":"t"}],"hidden":["x"]}',
    });
    await checker.load();
    expect(checker.found.single.title, 't');
  });
}
