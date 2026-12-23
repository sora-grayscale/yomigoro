import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/bloc/open_library_search_bloc/open_library_search_bloc.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';
import 'package:openreads/ui/search_ol_screen/widgets/search_batch_sheet.dart';

import '../japan_search_fixture.dart';
import 'harness.dart';

class _Shelf extends Fake implements BookCubit {
  final updates = StreamController<List<Book>>.broadcast();
  final added = <Book>[];
  final undone = <Book>[];
  @override
  Stream<List<Book>> get allBooks => updates.stream;

  @override
  Future<List<Book>> addSearchBatch(List<SearchAddition> jobs) async {
    for (final job in jobs) {
      added.add(job.book.copyWith(id: added.length + 1));
    }
    updates.add(added);
    return added;
  }

  @override
  Future<bool> undoSearchBatch(List<Book> books) async {
    undone.addAll(books);
    updates.add([]);
    return true;
  }
}

void main() {
  setUpAll(setUpUi);
  testWidgets('choose two volumes, add without dates, undo both',
      (tester) async {
    NDLSearchService.resetForTesting();
    final shelf = _Shelf();
    bookCubit = shelf;
    addTearDown(shelf.updates.close);
    final client = MockClient((r) async => r.url.host == 'jpsearch.go.jp'
        ? japan()
        : http.Response('<rss><channel></channel></rss>', 200));
    await pumpAt(
        tester,
        MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => OpenLibrarySearchBloc()),
              BlocProvider(create: (_) => DefaultBooksFormatCubit()),
              BlocProvider(create: (_) => DefaultBookTagsCubit()),
            ],
            child: SearchOLScreen(
                status: BookStatus.read,
                query: '葬送のフリーレン',
                ndlSearch: NDLSearchService(client: client),
                quickSearch: JapaneseQuickSearch(client: client))),
        width: 390,
        scale: 1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('まとめて選ぶ'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 2冊を選択'), findsOneWidget);
    await tester.tap(find.text('すべて選択'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2冊を選択'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(SearchBatchSheet), matching: find.text('読了に追加')));
    await tester.pumpAndSettle();
    expect(shelf.added.map((b) => b.isbn).toSet(),
        {'9784098501809', '9784098501816'});
    expect(
        shelf.added
            .every((b) => b.status == BookStatus.read && b.readings.isEmpty),
        isTrue);
    expect(find.text('本棚にあります'), findsNWidgets(2));
    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(shelf.undone.length, 2);
    expect(find.text('まとめて選ぶ'), findsOneWidget);
  });
  testWidgets(
      'select only volumes of one author in numeric order and retry after a failure',
      (tester) async {
    final attempts = <List<String>>[];
    NDLSearchResult volume(String author, int n) =>
        NDLSearchResult(title: 'ある物語 第$n巻', authors: [author]);
    await pumpAt(
        tester,
        SearchBatchSheet(
            books: [volume('甲', 10), volume('乙', 1), volume('甲', 2)],
            target: ShelfTab.wanted,
            save: (items, target) async {
              expect(target, ShelfTab.wanted);
              attempts.add(items.map((b) => b.title).toList());
              throw StateError('test');
            }),
        width: 360,
        scale: 1);
    expect(find.text('読了に追加'), findsNothing);
    await tester.tap(find.text('このシリーズの2冊を選択'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3冊を選択'), findsOneWidget);
    await tester.tap(find.text('ほしい本に追加'));
    await tester.pumpAndSettle();
    expect(attempts.single, ['ある物語 第2巻', 'ある物語 第10巻']);
    expect(find.text('2 / 3冊を選択'), findsOneWidget);
    await tester.tap(find.text('ほしい本に追加'));
    await tester.pumpAndSettle();
    expect(attempts.last, attempts.first);
    expect(attempts.length, 2);
    await tester.tap(find.text('このシリーズの2冊を解除'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 3冊を選択'), findsOneWidget);
  });
  testWidgets(
      'choose through a volume without inventing missing books or clearing other series',
      (tester) async {
    final saved = <String>[];
    await pumpAt(
        tester,
        SearchBatchSheet(
          books: [
            for (final n in [10, 1, 4, 2])
              NDLSearchResult(title: 'ある物語 第$n巻', authors: ['甲']),
            NDLSearchResult(title: '別の本', authors: ['乙']),
          ],
          target: ShelfTab.read,
          save: (items, status) async {
            saved.addAll(items.map((book) => book.title));
            throw StateError('retry');
          },
        ),
        width: 360,
        scale: 1);
    await tester.tap(find.text('すべて選択'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('何巻まで'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4巻まで（3冊）'));
    await tester.pumpAndSettle();
    expect(find.text('4 / 5冊を選択'), findsOneWidget);
    await tester.tap(find.text('読了に追加'));
    await tester.pumpAndSettle();
    expect(saved, ['ある物語 第1巻', 'ある物語 第2巻', 'ある物語 第4巻', '別の本']);
  });

  testWidgets('do not choose between two editions automatically',
      (tester) async {
    await pumpAt(
        tester,
        SearchBatchSheet(books: [
          for (final n in [1, 2, 2, 3])
            NDLSearchResult(title: '物語 第$n巻', authors: ['甲']),
        ], target: ShelfTab.read, save: (_, __) async => []),
        width: 360,
        scale: 1);
    expect(find.text('何巻まで'), findsNothing);
    expect(find.text('物語 第2巻'), findsNWidgets(2));
  });

  forEachSize('search selection fits', (tester, width, scale) async {
    await pumpAt(
        tester,
        SearchBatchSheet(books: [
          for (final n in [1, 2, 10])
            NDLSearchResult(title: '本の名前 第$n巻', authors: ['著者'])
        ], target: ShelfTab.read, save: (_, __) async => []),
        width: width,
        scale: scale,
        height: 640);
    expect(find.text('読了に追加').hitTestable(), findsOneWidget);
  });
}
