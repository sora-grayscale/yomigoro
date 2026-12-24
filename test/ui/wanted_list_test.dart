import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/wanted_screen/wanted_list.dart';

Book _book(int id, String title,
        {bool pinned = false,
        String? tags = wantTag,
        BookStatus status = BookStatus.forLater}) =>
    Book(
      id: id,
      title: title,
      author: 'a',
      status: status,
      tags: tags,
      pinned: pinned,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  test('the pinned books to buy are first, then by title', () {
    final books = wantedBooks([
      _book(1, 'C', pinned: true),
      _book(2, 'A'),
      _book(3, 'B', pinned: true),
      _book(4, 'D', pinned: true, tags: null),
      _book(5, 'E', pinned: true, status: BookStatus.read),
    ]);
    expect(books.map((e) => e.title), ['B', 'C', 'A']);
  });
}
