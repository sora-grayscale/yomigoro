import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/shelf_search.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/search_page/search_page.dart';

import 'harness.dart';

class _Shelf extends Fake implements BookCubit {
  @override
  final List<Book> allBooksNow = [
    Book(
      id: 1,
      title: '三体',
      author: '劉慈欣',
      isbn: '9784152098702',
      status: BookStatus.read,
      readings: [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    ),
  ];

  Map<int, String> memos = {};

  final results = StreamController<List<ShelfMatch>>.broadcast();

  @override
  Stream<List<ShelfMatch>> get searchBooks => results.stream;

  @override
  Future<void> getSearchBooks(String query) async {
    results.add(searchShelf(allBooksNow, query, memos: memos));
  }
}

void main() {
  setUpAll(setUpUi);

  testWidgets(
      'another volume can be added after conversion, even on a narrow screen',
      (tester) async {
    final shelf = _Shelf();
    bookCubit = shelf;
    await pumpAt(tester, const SearchPage(), width: 320, scale: 2);
    final field = find.byType(TextField);
    await tester.showKeyboard(field);
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: '三体',
      composing: TextRange(start: 0, end: 2),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('探して追加する'), findsNothing);
    await tester.enterText(field, '三体');
    await tester.pump();
    expect(find.text('探して追加する'), findsOneWidget);

    await tester.enterText(field, '9784152098702');
    await tester.pump();
    await tester.pump();
    expect(find.text('探して追加する'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await shelf.results.close();
  });

  forEachSize('books found, with where in the notes',
      (tester, width, scale) async {
    final shelf = _Shelf();
    bookCubit = shelf;
    await pumpAt(tester, const SearchPage(), width: width, scale: scale);
    shelf.memos = {1: 'とても長いメモの一部。' * 6};
    await tester.enterText(find.byType(TextField), 'メモの一部');
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.notes), findsOneWidget);
    await tester.tap(find.byTooltip('消去').first);
    await tester.pump();
    expect(find.byIcon(Icons.notes), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await shelf.results.close();
  });
}
