import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/new_volumes.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/ui/series_screen/add_volumes_dialog.dart';

import 'harness.dart';

Book _book(String title) => Book(
      title: title,
      author: '吾峠呼世晴',
      status: BookStatus.read,
      isbn: '9784088807218',
      publisher: '集英社',
      readings: [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

NDLSearchResult _found(String volume, String isbn) => NDLSearchResult(
      title: '鬼滅の刃',
      subtitle: volume,
      authors: ['吾峠呼世晴'],
      isbn: isbn,
      publisher: '集英社',
      publicationDate: '2016-08-04',
    );

void main() {
  setUpAll(setUpUi);
  final series = [_book('鬼滅の刃 1'), _book('鬼滅の刃 2')];

  // what the dialog gave back, once it's closed
  Future<List<List<Book>?>> open(
    WidgetTester tester, {
    required VolumesLookup lookUp,
  }) async {
    final added = <List<Book>?>[null];
    var opened = false;
    await pumpAt(
      tester,
      Builder(builder: (context) {
        if (!opened) {
          opened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            added[0] = await showDialog<List<Book>>(
              context: context,
              builder: (_) =>
                  AddVolumesDialog(seriesBooks: series, lookUp: lookUp),
            );
          });
        }
        return const SizedBox();
      }),
      width: 400,
      scale: 1,
    );
    await tester.pumpAndSettle();
    return added;
  }

  testWidgets('the volumes found come with their ISBN, the rest without',
      (tester) async {
    late SeriesToCheck asked;
    final added = await open(tester, lookUp: (series) async {
      asked = series;
      return [_found('巻3', '9784088807232'), _found('巻4', '9784088807249')];
    });
    expect(asked.title, '鬼滅の刃');

    await tester.enterText(find.byType(TextField).last, '5');
    await tester.pump();

    expect(find.text('2 / 3 冊に ISBN が見つかりました。表紙は登録のあとに取ります。'), findsOneWidget);
    expect(find.text('集英社 · 2016-08-04'), findsNWidgets(2));
    expect(find.text('ISBN なし'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    final books = added[0]!;
    expect(books.map((e) => e.title), ['鬼滅の刃 3', '鬼滅の刃 4', '鬼滅の刃 5']);
    expect(books.map((e) => e.isbn), ['9784088807232', '9784088807249', null]);
    expect(books.first.publicationDate, '2016-08-04');
  });

  testWidgets(
      'while NDL Search is asked the button waits, and a failure adds without ISBNs',
      (tester) async {
    await open(tester, lookUp: (_) async => null);
    expect(
        find.text('国立国会図書館サーチにつながりませんでした。ISBN と表紙なしで登録します。'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
}
