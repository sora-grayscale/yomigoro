import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/model/book.dart';

Book _book({String? codes, String? tags}) => Book(
      title: '本',
      author: '',
      status: BookStatus.read,
      readings: const [],
      tags: tags,
      classification: codes,
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  test('the codes of libraries, the same as the Go core', () {
    final cases =
        jsonDecode(File('core/testdata/category.json').readAsStringSync())
            as List;
    for (final c in cases) {
      expect(categoryOfCodes(c[0] as String)?.name ?? '', c[1],
          reason: c[0] as String);
    }
    expect(categoryOfCodes(null), null);
  });

  test('chosen by hand first, then the tag, then the codes', () {
    final book = _book(codes: 'ndc:913.6', tags: mangaTag);
    expect(categoryOf(book), BookCategory.manga);
    book.category = 'business';
    expect(categoryOf(book), BookCategory.business);
    // of a later version of the app
    book.category = 'poem';
    expect(categoryOf(book), BookCategory.manga);
    expect(categoryOf(_book(codes: 'ndc:913.6')), BookCategory.novel);
    expect(categoryOf(_book()), null);
  });

  test('the manga tag goes along with what is chosen', () {
    final manga =
        withCategory(_book(codes: 'ndc:913.6', tags: 'SF'), BookCategory.manga);
    expect(tagsOf(manga), ['SF', mangaTag]);
    final novel = withCategory(manga, null);
    expect(novel.category, null);
    expect(tagsOf(novel), ['SF']);
    expect(categoryOf(novel), BookCategory.novel);
    // with no codes, the tag given with the category goes with it
    final alone = withCategory(_book(tags: 'SF'), BookCategory.manga);
    expect(tagsOf(withCategory(alone, null)), ['SF']);
    // and one of its own stays
    expect(tagsOf(withCategory(_book(tags: mangaTag), null)), [mangaTag]);
    final tagged = withCategory(_book(tags: mangaTag), BookCategory.novel);
    expect(tagged.tags, null);
    expect(categoryOf(tagged), BookCategory.novel);
  });
}
