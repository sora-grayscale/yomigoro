import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/bloc/open_library_search_bloc/open_library_search_bloc.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';

import 'harness.dart';

class _Shelf extends Fake implements BookCubit {
  @override
  Stream<List<Book>> get allBooks => const Stream.empty();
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
