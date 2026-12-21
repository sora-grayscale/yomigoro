import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:openreads/resources/open_library_service.dart';

final _jpeg = Uint8List.fromList(List.filled(600, 7));

void main() {
  group('getCoverUrls', () {
    test('maps the asked ISBNs to large covers and skips missing ones',
        () async {
      Uri? asked;
      final client = MockClient((request) async {
        asked = request.url;
        return Response(
          jsonEncode({
            'ISBN:9780140328721': {
              'cover': {'large': 'https://covers.openlibrary.org/b/id/1-L.jpg'},
            },
            // an edition without a cover
            'ISBN:9780000000002': {
              'cover': {
                'large': 'https://covers.openlibrary.org/b/id/-1-L.jpg',
              },
            },
            'ISBN:014032872X': {'title': 'no cover'},
          }),
          200,
        );
      });

      final urls = await runWithClient(
        () => OpenLibraryService().getCoverUrls(
          ['978-0-14-032872-1', '9780000000002', '014032872x'],
        ),
        () => client,
      );

      expect(asked!.path, '/api/books');
      expect(
        asked!.queryParameters['bibkeys'],
        'ISBN:9780140328721,ISBN:9780000000002,ISBN:014032872X',
      );
      // keyed by the ISBN as it's saved in the book
      expect(urls, {
        '978-0-14-032872-1': 'https://covers.openlibrary.org/b/id/1-L.jpg',
      });
    });

    test('throws when Open Library answers with an error', () async {
      final client = MockClient((_) async => Response('busy', 503));

      expect(
        runWithClient(
          () => OpenLibraryService().getCoverUrls(['9780140328721']),
          () => client,
        ),
        throwsA(isA<ClientException>()),
      );
    });
  });

  group('getCover', () {
    test('Japanese books get their cover from Hanmoto', () async {
      final hosts = <String>[];
      final client = MockClient((request) async {
        hosts.add(request.url.host);
        return Response.bytes(_jpeg, 200);
      });

      final cover = await runWithClient(
        () => OpenLibraryService().getCover('9784101092058'),
        () => client,
      );

      expect(cover, _jpeg);
      expect(hosts, ['www.hanmoto.com']);
    });

    test('Japanese books missing in Hanmoto try Open Library', () async {
      final hosts = <String>[];
      final client = MockClient((request) async {
        hosts.add(request.url.host);
        return request.url.host == 'www.hanmoto.com'
            ? Response('', 404)
            : Response.bytes(_jpeg, 200);
      });

      final cover = await runWithClient(
        () => OpenLibraryService().getCover('9784101092058'),
        () => client,
      );

      expect(cover, _jpeg);
      expect(hosts, ['www.hanmoto.com', 'covers.openlibrary.org']);
    });

    test('is null when no one has the cover or it fails', () async {
      for (final status in [404, 500]) {
        final client = MockClient((_) async => Response('', status));

        final cover = await runWithClient(
          () => OpenLibraryService().getCover('9784101092058'),
          () => client,
        );

        expect(cover, isNull, reason: 'status $status');
      }
    });
  });

  group('findCover', () {
    Future<Uint8List?> find(Response Function(Uri url) answer) => runWithClient(
          () => OpenLibraryService().findCover('9784101092058'),
          () => MockClient((request) async => answer(request.url)),
        );

    test('is null when every source says there is no cover', () async {
      expect(await find((_) => Response('', 404)), isNull);
    });

    test('throws when a source failed and none had the cover', () async {
      expect(
        find((url) => url.host == 'www.hanmoto.com'
            ? Response('', 500)
            : Response('', 404)),
        throwsA(isA<ClientException>()),
      );
    });

    test('a cover from another source is enough after a failure', () async {
      expect(
        await find((url) => url.host == 'www.hanmoto.com'
            ? Response('', 500)
            : Response.bytes(_jpeg, 200)),
        _jpeg,
      );
    });
  });

  test('getCoverByUrl tells a missing cover from a failed download', () async {
    Future<Uint8List?> coverWith(int status, [List<int>? body]) =>
        runWithClient(
          () => OpenLibraryService()
              .getCoverByUrl('https://covers.openlibrary.org/b/id/1-L.jpg'),
          () => MockClient(
            (_) async => Response.bytes(body ?? const [], status),
          ),
        );

    expect(await coverWith(404), isNull);
    // a tiny image is a placeholder
    expect(await coverWith(200, [1, 2, 3]), isNull);
    expect(await coverWith(200, _jpeg), _jpeg);
    expect(coverWith(503), throwsA(isA<ClientException>()));
  });
}
