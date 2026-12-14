import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/model/book_memo.dart';

BookMemo _memo(String text, {int? page, int day = 1}) => BookMemo(
      bookId: 1,
      page: page,
      text: text,
      created: DateTime(2026, 12, day),
    );

void main() {
  test('reads back what it writes, and not rows that can not be read', () {
    final memo = BookMemo(
      id: 3,
      bookId: 7,
      page: 120,
      text: '一節',
      created: DateTime(2026, 12, 14, 21, 30),
    );
    final back = BookMemo.fromJSON(memo.toJSON())!;
    expect(back.id, 3);
    expect(back.bookId, 7);
    expect(back.page, 120);
    expect(back.text, '一節');
    expect(back.created, DateTime(2026, 12, 14, 21, 30));

    expect(BookMemo.fromJSON({'book_id': 1, 'text': 'a'}), isNull);
    expect(
      BookMemo.fromJSON(
          {'book_id': 1, 'text': 'a', 'created': 'x', 'page': null}),
      isNull,
    );
    expect(
      BookMemo.fromJSON({
        'book_id': 1,
        'text': 'a',
        'created': '2026-12-01T00:00:00.000',
        'page': '3',
      }),
      isNull,
    );
  });

  test('by page, the ones without a page last, then as written', () {
    final memos = [
      _memo('no page', day: 1),
      _memo('p.30', page: 30),
      _memo('p.5 later', page: 5, day: 3),
      _memo('p.5', page: 5, day: 2),
    ]..sort(BookMemo.compare);
    expect(memos.map((e) => e.text), ['p.5', 'p.5 later', 'p.30', 'no page']);
  });

  test('the text searched is the memos, one on each line, without pages', () {
    expect(
      BookMemos.textOf([_memo('一節', page: 12), _memo('考え\n続き')]),
      '一節\n考え 続き',
    );
  });
}
