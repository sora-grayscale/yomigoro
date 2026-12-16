import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/next_to_read.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

final _now = DateTime(2026, 12, 14);

Book _book(
  String title, {
  BookStatus status = BookStatus.forLater,
  DateTime? added,
  DateTime? finished,
  int? pages,
  String? tags,
}) =>
    Book(
      title: title,
      author: '著者',
      status: status,
      pages: pages,
      tags: tags,
      readings: [if (finished != null) Reading(finishDate: finished)],
      dateAdded: added ?? DateTime(2026, 12, 1),
      dateModified: DateTime(2026, 12, 1),
    );

Map<NextReason, String> _picks(List<Book> books) => {
      for (final p in nextToRead(books, now: _now)) p.reason: p.book.title,
    };

void main() {
  test('upper/lower and first/last pairs do not require a middle', () {
    for (final pair in [
      ['上', '下'],
      ['前編', '後編']
    ]) {
      final first = _book('物語 ${pair.first}', status: BookStatus.inProgress)
        ..id = 1;
      final last = _book('物語 ${pair.last}')..id = 2;
      expect(nextAfterFinish(first, [last, first], now: _now), same(last));
      expect(first.status, BookStatus.inProgress);
    }
  });

  test('a registered middle takes priority, even if it is not owned', () {
    final first = _book('物語 上', status: BookStatus.read);
    final last = _book('物語 下', pages: 50, added: DateTime(2020));
    final middle = _book('物語 中');
    expect(_picks([last, first, middle]), {NextReason.continueSeries: '物語 中'});
    middle.tags = wantTag;
    expect(_picks([last, first, middle]), isEmpty);
    middle.tags = null;
    middle.status = BookStatus.unfinished;
    expect(_picks([last, first, middle]), isEmpty);
    middle.status = BookStatus.read;
    expect(_picks([last, first, middle]), {NextReason.continueSeries: '物語 下'});
    middle.deleted = true;
    expect(_picks([last, first, middle]), {NextReason.continueSeries: '物語 下'});
  });

  test('a gap cannot reappear as a short or long waiting suggestion', () {
    final first = _book('物語 1', status: BookStatus.read);
    final third = _book('物語 3', pages: 10, added: DateTime(2010));
    final otherEdition = _book('物語 下', pages: 20);
    expect(_picks([first, third, otherEdition]), isEmpty);
    expect(_picks([first, third, _book('物語 2', tags: wantTag)]), isEmpty);
  });

  test('the just finished book wins same-day ties regardless of shelf order',
      () {
    final first = _book('物語 上', status: BookStatus.inProgress)..id = 1;
    final last = _book('物語 下')..id = 2;
    final other = _book('日記 1', status: BookStatus.read, finished: _now)
      ..id = 3;
    final otherNext = _book('日記 2')..id = 4;
    final books = [otherNext, other, first, last];
    expect(nextAfterFinish(first, books, now: _now), same(last));
    expect(
        nextAfterFinish(first, books.reversed.toList(), now: _now), same(last));
  });

  test('a projected finish suggests the sequel without changing the shelf', () {
    final current = _book('One piece 1', status: BookStatus.inProgress)..id = 1;
    final sequel = _book('One piece 2')..id = 2;
    final short = _book('短編', pages: 12)..id = 3;
    expect(nextAfterFinish(current, [current, short, sequel], now: _now),
        same(sequel));
    expect(current.status, BookStatus.inProgress);
    expect(current.readings, isEmpty);
    expect(sequel.status, BookStatus.forLater);
    sequel.tags = wantTag;
    short.deleted = true;
    expect(
        nextAfterFinish(current, [current, short, sequel], now: _now), isNull);
  });

  test('the next volume of the series read last', () {
    final picks = _picks([
      _book('One piece 1',
          status: BookStatus.read, finished: DateTime(2026, 11, 1)),
      _book('One piece 3'),
      _book('One piece 2'),
      _book('ドラゴンボール 1',
          status: BookStatus.read, finished: DateTime(2026, 5, 1)),
      _book('ドラゴンボール 2'),
    ]);
    expect(picks[NextReason.continueSeries], 'One piece 2');
  });

  test('only the volume right after one read', () {
    // vol. 1 read, only vol. 12 owned
    expect(
      _picks([
        _book('One piece 1',
            status: BookStatus.read, finished: DateTime(2026, 11, 1)),
        _book('One piece 12'),
      ]).containsKey(NextReason.continueSeries),
      isFalse,
    );
    // 1-3 and a borrowed 10 read: 4 is next
    expect(
      _picks([
        for (final v in [1, 2, 3, 10])
          _book('One piece $v',
              status: BookStatus.read, finished: DateTime(2026, 11, v)),
        _book('One piece 4'),
      ])[NextReason.continueSeries],
      'One piece 4',
    );
  });

  test('a volume read and put back does not hide the next one', () {
    expect(
      _picks([
        _book('One piece 1', finished: DateTime(2026, 11, 1)),
        _book('One piece 2'),
      ])[NextReason.continueSeries],
      'One piece 2',
    );
  });

  test('no volume of a series being read, for any reason', () {
    final picks = nextToRead([
      _book('One piece 1',
          status: BookStatus.read, finished: DateTime(2026, 11, 1)),
      _book('One piece 2', status: BookStatus.inProgress),
      _book('One piece 3', pages: 10, added: DateTime(2020)),
      _book('other', pages: 300),
    ], now: _now);
    expect(picks.map((p) => p.book.title), isNot(contains('One piece 3')));
  });

  test('no next volume of a series being read', () {
    final picks = _picks([
      _book('One piece 1',
          status: BookStatus.read, finished: DateTime(2026, 11, 1)),
      _book('One piece 2', status: BookStatus.inProgress),
      _book('One piece 3'),
    ]);
    expect(picks.containsKey(NextReason.continueSeries), isFalse);
  });

  test('the one waiting longest, after three months', () {
    expect(
      _picks([
        _book('a', added: DateTime(2026, 11, 1)),
        _book('b', added: DateTime(2024, 3, 1)),
      ])[NextReason.waitingLong],
      'b',
    );
    expect(
      _picks([_book('a', added: DateTime(2026, 11, 1))])
          .containsKey(NextReason.waitingLong),
      isFalse,
    );
  });

  test('the shortest, each book once, later volumes and ほしい left out', () {
    final picks = _picks([
      _book('long', pages: 800, added: DateTime(2020)),
      _book('short', pages: 120),
      // a later volume isn't offered before the first one not read
      _book('Series 2', pages: 50),
      _book('Series 1', pages: 300),
      _book('wanted', pages: 10, tags: wantTag),
    ]);
    expect(picks[NextReason.waitingLong], 'long');
    expect(picks[NextReason.short], 'short');
  });

  test('months waited', () {
    final book = _book('a', added: DateTime(2025, 10, 20));
    expect(monthsWaited(book, DateTime(2026, 12, 19)), 13);
    expect(monthsWaited(book, DateTime(2026, 12, 20)), 14);
    // from the 31st to the last day of a shorter month
    final end = _book('b', added: DateTime(2026, 8, 31));
    expect(monthsWaited(end, DateTime(2026, 11, 30)), 3);
    expect(monthsWaited(end, DateTime(2026, 11, 29)), 2);
  });
}
