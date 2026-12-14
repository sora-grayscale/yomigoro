import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

var _nextId = 1;

Book _book(
  String title, {
  String author = '尾田栄一郎',
  BookStatus status = BookStatus.read,
  String? tags,
}) =>
    Book(
      id: _nextId++,
      title: title,
      author: author,
      tags: tags,
      status: status,
      readings: [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  group('groupSeries', () {
    test('shows a series of two or more books as its newest volume', () {
      final one = _book('One piece 1');
      final three = _book('One piece 3');
      final other = _book('容疑者Xの献身', author: '東野圭吾');
      final single = _book('鬼滅の刃 1', author: '吾峠呼世晴');

      final groups = <int, SeriesGroup>{};
      final result = groupSeries([one, other, three, single], groups);

      expect(result, [three, other, single]);
      expect(groups.keys, [three.id]);
      expect(groups[three.id]!.books, [one, three]);
      expect(groups[three.id]!.title, 'One piece');
    });

    test('or as the next volume to read', () {
      final three = _book('One piece 3');
      final five = _book('One piece 5');

      final groups = <int, SeriesGroup>{};
      final result = groupSeries([five, three], groups, firstVolume: true);

      expect(result, [three]);
      expect(groups.keys, [three.id]);
    });

    test('not as a book without a volume', () {
      final five = _book('鬼滅の刃 5', author: '吾峠呼世晴');
      final fanbook = _book('ファンブック', author: '吾峠呼世晴')..seriesName = '鬼滅の刃';

      final result = groupSeries([fanbook, five], {}, firstVolume: true);
      expect(result, [five]);
    });
  });

  group('groupByAuthor', () {
    test('keeps the order within an author', () {
      final b1 = _book('B 1', author: 'b');
      final a1 = _book('A 1', author: 'a');
      final b2 = _book('B 2', author: 'b');

      final grouped = groupByAuthor([b1, a1, b2], isAsc: true);
      expect(grouped, [a1, b1, b2]);
      expect(
        [for (var i = 0; i < grouped.length; i++) startsNewAuthor(grouped, i)],
        [true, true, false],
      );
      expect(groupByAuthor([b1, a1, b2], isAsc: false), [b1, b2, a1]);
    });
  });

  group('SeriesProgress', () {
    test('finds the last volume read and the next one', () {
      final progress = SeriesProgress([
        _book('One piece 1'),
        _book('One piece 2'),
        _book('One piece 4', status: BookStatus.forLater),
      ]);

      expect(progress.readUpTo, 2);
      expect(progress.next, 4);
      expect(progress.nextIsOwned, true);
      expect(progress.missing, ['3']);
    });

    test('a volume read again was read', () {
      final rereading = _book('One piece 3', status: BookStatus.inProgress)
        ..readings = [
          Reading(finishDate: DateTime(2026, 1, 1)),
          Reading(startDate: DateTime(2026, 12, 1)),
        ];
      final progress = SeriesProgress(
          [_book('One piece 1'), _book('One piece 2'), rereading]);

      expect(progress.readUpTo, 3);
      expect(progress.next, 4);
    });

    test('suggests the volume after the last one read', () {
      final progress =
          SeriesProgress([_book('One piece 1'), _book('One piece 2')]);

      expect(progress.next, 3);
      expect(progress.nextIsOwned, false);
      expect(progress.missing, isEmpty);
    });

    test('ignores 上・下 and unlikely numbers', () {
      final upperLower =
          SeriesProgress([_book('ノルウェイの森 上'), _book('ノルウェイの森 下')]);
      expect(upperLower.readUpTo, null);
      expect(upperLower.missing, isEmpty);
      expect(SeriesProgress([_book('ノルウェイの森 上')]).missing, ['下']);
      expect(SeriesProgress([_book('1Q84 BOOK1(後編)')]).missing, ['前編']);
      expect(SeriesProgress([_book('Apollo 1'), _book('Apollo 500')]).missing,
          isEmpty);
    });
  });

  test('formatVolume', () {
    expect(formatVolume(3), '3');
    expect(formatVolume(10.5), '10.5');
  });

  test('SeriesProgress counts wanted volumes as missing', () {
    final progress = SeriesProgress([
      _book('One piece 1'),
      _book('One piece 2', status: BookStatus.forLater, tags: 'ほしい'),
      _book('One piece 3', status: BookStatus.forLater),
    ]);

    expect(progress.missing, ['2']);
    expect(progress.next, 3);
  });

  test('SeriesProgress of a completed series has no next volume to get', () {
    final progress = SeriesProgress([
      _book('One piece 1'),
      _book('One piece 2', tags: '完結'),
    ]);

    expect(progress.completed, true);
    expect(progress.next, null);
  });
}
