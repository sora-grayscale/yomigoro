import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:hydrated_bloc/hydrated_bloc.dart' show HydratedBloc;
import 'package:http/testing.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/bloc/open_library_search_bloc/open_library_search_bloc.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/ui/search_ol_screen/widgets/edition_card.dart';
import 'package:openreads/ui/search_ol_screen/widgets/quick_add.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/title_names.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';

import '../japan_search_fixture.dart';
import 'harness.dart';

class _Shelf extends Fake implements BookCubit {
  @override
  Stream<List<Book>> get allBooks => const Stream.empty();
}

class _QuickShelf extends Fake implements BookCubit {
  final updates = StreamController<List<Book>>.broadcast();
  final started = <Book>[];
  final release = Completer<void>();
  Book? undone;
  @override
  Stream<List<Book>> get allBooks => updates.stream;

  @override
  Future<Book?> addSearchBook(
      Book book, List<String> covers, Future<Book?> Function()? enrich) async {
    started.add(book);
    expect(covers.first, contains(book.isbn!));
    expect(enrich, isNotNull);
    await release.future;
    final saved = book.copyWith(id: 41 + started.length);
    updates.add([...started]);
    return saved;
  }

  @override
  Future<bool> undoSearchAdd(Book saved) async {
    undone = saved;
    updates.add(started.where((b) => b.isbn != saved.isbn).toList());
    return true;
  }
}

http.Response candidates() => http.Response.bytes(
    utf8.encode(jsonEncode({
      'docs': [
        {
          'title': 'Frieren',
          'author_name': ['山田鐘人', 'アベツカサ'],
          'isbn': ['9781974753567'],
          'editions': {
            'docs': [
              {
                'title': '葬送のフリーレン 1',
                'language': ['jpn'],
                'isbn': ['9784098501809', '4098501805'],
              },
              {
                'title': '葬送のフリーレン 2',
                'language': ['eng'],
                'isbn': ['9784061848931'],
              },
              {
                'title': '葬送のフリーレン 3',
                'language': ['jpn'],
                'isbn': ['9784061848931', '9784062748681'],
              },
            ]
          },
        }
      ]
    })),
    200);

void main() {
  setUpAll(setUpUi);
  setUp(() => HydratedBloc.storage = MemoryStorage());
  for (final target in ['pile', 'wanted', 'read', 'reading']) {
    final wanted = target == 'wanted';
    final read = target == 'read';
    final reading = target == 'reading';
    testWidgets('save once and undo without leaving results, target=$target',
        (tester) async {
      NDLSearchService.resetForTesting();
      final shelf = _QuickShelf();
      bookCubit = shelf;
      addTearDown(shelf.updates.close);
      final ndl = Completer<http.Response>();
      await pumpAt(
          tester,
          MultiBlocProvider(
              providers: [
                BlocProvider(create: (_) => DefaultBooksFormatCubit()),
                BlocProvider(
                    create: (_) => DefaultBookTagsCubit()..updateTag('非公開')),
                BlocProvider(create: (_) => OpenLibrarySearchBloc()),
              ],
              child: SearchOLScreen(
                status: wanted ? BookStatus.forLater : BookStatus.read,
                wanted: wanted,
                query: '葬送のフリーレン',
                ndlSearch:
                    NDLSearchService(client: MockClient((_) => ndl.future)),
                quickSearch: JapaneseQuickSearch(
                    client: MockClient((_) async => candidates())),
              )),
          width: 360,
          scale: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      // one button, for where it was chosen to go; the others are a press
      // away
      final first = find.text(wanted ? 'ほしい本に追加' : '読了に追加');
      expect(first, findsOneWidget);
      expect(find.text('積読に追加'), findsNothing);
      if (!wanted && !read) {
        await tester.tap(find.byTooltip('ほかの場所に追加'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      final button =
          wanted || read ? first : find.text(reading ? '読書中に追加' : '積読に追加').last;
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      final book = shelf.started.single;
      expect(book.isbn, '9784098501809');
      expect(
          book.status,
          read
              ? BookStatus.read
              : reading
                  ? BookStatus.inProgress
                  : BookStatus.forLater);
      expect(book.readings, reading ? hasLength(1) : isEmpty);
      expect(hasTag(book, privateTag), isTrue);
      expect(hasTag(book, wantTag), wanted);
      shelf.release.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('本棚にあります'), findsOneWidget);
      expect(find.text('葬送のフリーレン 1'), findsOneWidget);
      expect(find.text('次を検索'), findsOneWidget);
      if (read) {
        expect(find.textContaining('日付なし'), findsOneWidget);
        await tester.tap(find.text('次を検索'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('1冊追加しました'), findsOneWidget);
        final input = tester.widget<TextField>(find.byType(TextField));
        expect(input.controller!.text, isEmpty);
        expect(input.focusNode!.hasFocus, isTrue);
      }
      await tester.tap(find.text('元に戻す'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(shelf.undone?.id, 42);
      if (!read) expect(button, findsOneWidget);
      expect(find.text('次を検索'), findsNothing);
      expect(find.text('1冊追加しました'), findsNothing);
      ndl.complete(http.Response('', 503));
      await tester.pump();
      await tester.pump();
    });
  }

  forEachSize('a series shown for a volume says so',
      (tester, width, scale) async {
    NDLSearchService.resetForTesting();
    final shelf = _QuickShelf();
    bookCubit = shelf;
    addTearDown(shelf.updates.close);
    await pumpAt(
        tester,
        MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => DefaultBooksFormatCubit()),
              BlocProvider(create: (_) => DefaultBookTagsCubit()),
              BlocProvider(create: (_) => OpenLibrarySearchBloc()),
            ],
            child: SearchOLScreen(
              status: BookStatus.read,
              query: '葬送のフリーレン 30',
              titleNames: TitleNames(
                  client: MockClient((_) async => http.Response('', 503))),
              ndlSearch: NDLSearchService(
                  client: MockClient((_) => Completer<http.Response>().future)),
              quickSearch:
                  JapaneseQuickSearch(client: MockClient((_) async => japan())),
            )),
        width: width,
        scale: scale);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('この巻はまだ見つかっていません'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });

  testWidgets('two searches add two finished books without leaving the screen',
      (tester) async {
    NDLSearchService.resetForTesting();
    final shelf = _QuickShelf()..release.complete();
    bookCubit = shelf;
    addTearDown(shelf.updates.close);
    final ndl = Completer<http.Response>();
    var now = DateTime(2026);
    await pumpAt(
        tester,
        MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => DefaultBooksFormatCubit()),
            BlocProvider(
                create: (_) => DefaultBookTagsCubit()..updateTag(wantTag)),
            BlocProvider(create: (_) => OpenLibrarySearchBloc()),
          ],
          child: SearchOLScreen(
            status: BookStatus.forLater,
            ndlSearch: NDLSearchService(client: MockClient((_) => ndl.future)),
            quickSearch: JapaneseQuickSearch(
                clock: () => now,
                client: MockClient((request) async {
                  if (request.url.host != 'openlibrary.org') return ndl.future;
                  if (request.url.queryParameters['q']!.contains('こころ')) {
                    return http.Response.bytes(
                        utf8.encode(jsonEncode({
                          'docs': [
                            {
                              'author_name': ['夏目漱石'],
                              'editions': {
                                'docs': [
                                  {
                                    'title': 'こころ',
                                    'language': ['jpn'],
                                    'isbn': ['9784101010137']
                                  }
                                ]
                              }
                            }
                          ]
                        })),
                        200);
                  }
                  return candidates();
                })),
          ),
        ),
        width: 360,
        scale: 1);
    final field = find.byType(TextField);
    for (final title in ['葬送のフリーレン', 'こころ']) {
      now = now.add(const Duration(seconds: 3));
      await tester.enterText(field, title);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      if (title == '葬送のフリーレン') {
        await tester.tap(find.byTooltip('ほかの場所に追加'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      // the next book goes where the one before was put
      await tester.tap(find.text('ほしい本に追加'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      await tester.tap(find.text('次を検索'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('2冊追加しました'), findsOneWidget);
    expect(
        shelf.started.map((b) => b.isbn), ['9784098501809', '9784101010137']);
    for (final book in shelf.started) {
      expect(book.status, BookStatus.forLater);
      expect(book.readings, isEmpty);
      expect(hasTag(book, wantTag), isTrue);
    }
    ndl.complete(http.Response('', 503));
    await tester.pump();
    await tester.pump();
  });

  forEachSize('the arrow is as high as the button and adds elsewhere',
      (tester, width, scale) async {
    final added = <ShelfTab>[];
    await pumpAt(
        tester,
        Align(
            alignment: Alignment.topLeft,
            child:
                QuickAddButton(target: ShelfTab.inProgress, onAdd: added.add)),
        width: width,
        scale: scale);
    final arrow = find.byTooltip('ほかの場所に追加');
    expect(tester.getSize(arrow).height,
        tester.getSize(find.widgetWithText(FilledButton, '読書中に追加')).height);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(find.text('中断に追加'), findsNothing);
    // a press beside the menu only closes it
    await tester.tap(find.text('読書中に追加'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(added, isEmpty);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ほしい本に追加'));
    await tester.pumpAndSettle();
    expect(added, [ShelfTab.wanted]);
  });

  forEachSize('edition actions wrap and the title opens review',
      (tester, width, scale) async {
    var reviews = 0;
    await pumpAt(
        tester,
        ListView(children: [
          EditionCard(
              book: NDLSearchResult(
                  title: 'こころ',
                  authors: ['夏目漱石'],
                  isbn: '9784101010137',
                  pages: 999,
                  publicationYear: 2026,
                  publisher: '新潮社'),
              source: 'Japan Search',
              owned: false,
              onEdit: () => reviews++,
              onAdd: (_) => fail('unexpected add')),
        ]),
        width: width,
        scale: scale);
    await tester.tap(find.text('こころ'));
    expect(reviews, 1);
  });

  testWidgets('title preview requires opt-in, committed text and 300 ms idle',
      (tester) async {
    bookCubit = _Shelf();
    final requests = <Uri>[];
    await pumpAt(
        tester,
        BlocProvider(
            create: (_) => OpenLibrarySearchBloc(),
            child: SearchOLScreen(
              status: BookStatus.forLater,
              quickSearch:
                  JapaneseQuickSearch(client: MockClient((request) async {
                requests.add(request.url);
                return japan();
              })),
            )),
        width: 360,
        scale: 1);
    final field = find.byType(TextField);
    await tester.enterText(field, '葬送');
    await tester.pump(const Duration(seconds: 1));
    expect(requests, isEmpty);
    await tester.enterText(field, '');
    await tester.tap(find.byTooltip('タイトルの先読み'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('オンにする'));
    await tester.pumpAndSettle();
    for (final label in ['著者', 'ISBN']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.enterText(field, '山田鐘人');
      await tester.pump(const Duration(seconds: 1));
      expect(requests, isEmpty);
      await tester.enterText(field, '');
      await tester.pump();
    }
    await tester.tap(find.text('すべて'));
    await tester.pumpAndSettle();
    await tester.enterText(field, '葬');
    await tester.pump(const Duration(seconds: 1));
    tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: '葬送', composing: TextRange(start: 0, end: 2)));
    await tester.pump(const Duration(seconds: 1));
    expect(requests, isEmpty);
    await tester.enterText(field, '葬送');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.enterText(field, '葬送の');
    await tester.pump(const Duration(milliseconds: 299));
    expect(requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(requests.single.host, 'jpsearch.go.jp');
    expect(requests.single.queryParameters['keyword'], '葬送の');
    expect(find.text('葬送のフリーレン VOL.1').hitTestable(), findsOneWidget);
    await tester.enterText(field, '葬送のフリーレン 2');
    await tester.pump();
    expect(find.text('葬送のフリーレン VOL.1'), findsNothing);
    expect(find.text('葬送のフリーレン VOL.2'), findsOneWidget);
    await tester.tap(find.byTooltip('タイトルの先読み'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('オフにする'));
    await tester.pumpAndSettle();
    await tester.enterText(field, '別の本');
    await tester.pump(const Duration(seconds: 1));
    expect(requests, hasLength(1));
    expect(find.text('葬送のフリーレン VOL.2'), findsNothing);
  });

  test('uses a unique Japanese edition ISBN and respects mode and volume',
      () async {
    var calls = 0;
    var now = DateTime(2026);
    final quick = JapaneseQuickSearch(
        clock: () => now,
        client: MockClient((request) async {
          calls++;
          expect(request.url.queryParameters['q'], endsWith('language:jpn'));
          expect(
              request.url.queryParameters['fields'], isNot(contains('cover')));
          return candidates();
        }));
    const title = '葬送のフリーレン';
    final matches = await quick.search(title, NDLSearchMode.general);
    expect(matches.single.isbn, '9784098501809');
    expect(matches.single.title, '$title 1');
    expect(await quick.search(title, NDLSearchMode.author), isEmpty);
    expect(await quick.search('山田鐘人', NDLSearchMode.author), isEmpty);
    expect(calls, 1);
    now = now.add(const Duration(seconds: 2));
    expect(await quick.search('$title 13巻', NDLSearchMode.title), isEmpty);
    expect(calls, 2);
    now = now.add(const Duration(seconds: 2));
    expect(await quick.search('山田鐘人', NDLSearchMode.author), hasLength(1));
  });

  testWidgets('a fast NDL answer does not send the query to Open Library',
      (tester) async {
    NDLSearchService.resetForTesting();
    bookCubit = _Shelf();
    var requests = 0;
    await pumpAt(
        tester,
        BlocProvider(
          create: (_) => OpenLibrarySearchBloc(),
          child: SearchOLScreen(
            status: BookStatus.forLater,
            query: '葬送のフリーレン',
            ndlSearch: NDLSearchService(
                client: MockClient((_) async => http.Response.bytes(
                    utf8.encode(
                        '<rss xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><item><dc:title>葬送のフリーレン</dc:title></item></channel></rss>'),
                    200))),
            quickSearch: JapaneseQuickSearch(client: MockClient((_) async {
              requests++;
              return candidates();
            })),
          ),
        ),
        width: 360,
        scale: 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('葬送のフリーレン'), findsWidgets);
    expect(requests, 0);
  });

  testWidgets('a title typed after an ISBN is searched as words',
      (tester) async {
    NDLSearchService.resetForTesting();
    bookCubit = _Shelf();
    final bloc = OpenLibrarySearchBloc()..add(const OpenLibrarySearchSetISBN());
    addTearDown(bloc.close);
    await pumpAt(
        tester,
        BlocProvider.value(
          value: bloc,
          child: SearchOLScreen(
            status: BookStatus.forLater,
            ndlSearch: NDLSearchService(
                client: MockClient((_) async => http.Response.bytes(
                    utf8.encode(
                        '<rss xmlns:dc="http://purl.org/dc/elements/1.1/"><channel><item><dc:title>葬送のフリーレン</dc:title></item></channel></rss>'),
                    200))),
            quickSearch: JapaneseQuickSearch(
                client: MockClient((_) async => candidates())),
          ),
        ),
        width: 360,
        scale: 1);
    await tester.enterText(find.byType(TextField), '葬送のフリーレン');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(bloc.state, isA<OpenLibrarySearchGeneral>());
    // in the field and in a book found
    expect(find.text('葬送のフリーレン'), findsNWidgets(2));
  });

  testWidgets('a 220 ms reply is selectable within 300 ms of submission',
      (tester) async {
    NDLSearchService.resetForTesting();
    bookCubit = _Shelf();
    final slow = Completer<http.Response>();
    await pumpAt(
        tester,
        BlocProvider(
          create: (_) => OpenLibrarySearchBloc(),
          child: SearchOLScreen(
            status: BookStatus.forLater,
            ndlSearch: NDLSearchService(client: MockClient((_) => slow.future)),
            quickSearch:
                JapaneseQuickSearch(client: MockClient((request) async {
              if (request.url.host != 'openlibrary.org') return slow.future;
              await Future<void>.delayed(const Duration(milliseconds: 220));
              return candidates();
            })),
          ),
        ),
        width: 360,
        scale: 1.3);
    await tester.enterText(find.byType(TextField), '葬送のフリーレン');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    // 18 frames at 16 ms, with the two other catalogs still waiting.
    for (var frame = 0; frame < 18; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('葬送のフリーレン 1').hitTestable(), findsOneWidget);
    slow.complete(http.Response('', 503));
    await tester.pump();
    await tester.pump();
  });

  testWidgets('Japanese candidates appear before NDL and survive an NDL outage',
      (tester) async {
    NDLSearchService.resetForTesting();
    bookCubit = _Shelf();
    final ndl = Completer<http.Response>();
    await pumpAt(
        tester,
        BlocProvider(
          create: (_) => OpenLibrarySearchBloc(),
          child: SearchOLScreen(
            status: BookStatus.forLater,
            query: '葬送のフリーレン',
            ndlSearch: NDLSearchService(client: MockClient((_) => ndl.future)),
            quickSearch: JapaneseQuickSearch(
                client: MockClient((_) async => candidates())),
          ),
        ),
        width: 360,
        scale: 1.3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('葬送のフリーレン 1'), findsOneWidget);
    expect(find.textContaining('9784098501809'), findsOneWidget);
    ndl.complete(http.Response('', 503));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('葬送のフリーレン 1'), findsOneWidget);
    expect(find.textContaining('NDLサーチに接続できませんでした'), findsOneWidget);
  });
}
