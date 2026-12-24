import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openreads/resources/cover_finder.dart';

const _entity = 'http://www.wikidata.org/entity/';
const _direct = 'http://www.wikidata.org/prop/direct/';

/// Answers by host and path; anything else is not found
class _Sites {
  _Sites(this.answers, {this.claims = const {}});

  final Map<String, Object> answers;
  // by item, then property
  final Map<String, Map<String, List<String>>> claims;
  final requests = <http.Request>[];
  int status = 200;
  // hosts refusing the key
  Set<String> refusing = const {};

  late final client = MockClient((request) async {
    requests.add(request);
    if (status != 200) return http.Response('', status);
    if (refusing.contains(request.url.host)) return http.Response('{}', 401);
    if (request.url.host == 'query.wikidata.org') {
      return http.Response(
          jsonEncode({
            'results': {
              'bindings': [
                for (final item in claims.entries)
                  for (final property in item.value.entries)
                    for (final value in property.value)
                      {
                        'item': {'value': '$_entity${item.key}'},
                        'p': {'value': '$_direct${property.key}'},
                        'v': {'value': value},
                      },
              ],
            },
          }),
          200);
    }
    final answer = answers['${request.url.host}${request.url.path}'];
    if (answer == null) return http.Response('', 404);
    return answer is String
        ? http.Response(answer, 200)
        : http.Response.bytes(utf8.encode(jsonEncode(answer)), 200);
  });

  List<String> get hosts => [for (final r in requests) r.url.host];
}

final _tmdb = {
  'api.themoviedb.org/3/movie/129': {'poster_path': '/abc.jpg'},
  'image.tmdb.org/t/p/w500/abc.jpg': 'poster',
};
final _tvmaze = {
  'api.tvmaze.com/shows/69956': {
    'url': 'https://www.tvmaze.com/shows/69956/frieren',
    'image': {'original': 'https://static.tvmaze.com/uploads/1.jpg'},
  },
  'static.tvmaze.com/uploads/1.jpg': 'frieren',
};

void main() {
  test('with a key, the Japanese poster of TMDB', () async {
    final sites = _Sites(_tmdb);
    final cover = await CoverFinder(client: sites.client).find(
        'Q155653', 'movie', {'tmdb_movie': '129'},
        tmdbKey: '0123456789abcdef0123456789abcdef');
    expect(cover!.source, coverTmdb);
    expect(cover.page, 'https://www.themoviedb.org/movie/129');
    expect(utf8.decode(cover.image), 'poster');
    final asked = sites.requests.first.url.queryParameters;
    expect(asked['language'], 'ja-JP');
    expect(asked['api_key'], '0123456789abcdef0123456789abcdef');
    // Wikidata isn't needed for it
    expect(sites.hosts, ['api.themoviedb.org', 'image.tmdb.org']);
  });

  test('a token of v4 goes in the header, not the address', () async {
    final sites = _Sites(_tmdb);
    final token = 'e' * 60;
    await CoverFinder(client: sites.client)
        .find('Q155653', 'movie', {'tmdb_movie': '129'}, tmdbKey: token);
    final asked = sites.requests.first;
    expect(asked.headers['Authorization'], 'Bearer $token');
    expect('${asked.url}', isNot(contains(token)));
    // nor to the images
    expect(sites.requests.last.headers, isNot(contains('Authorization')));
  });

  test('what a work is about, by its number and in Japanese', () async {
    final sites = _Sites({
      'api.themoviedb.org/3/tv/9': {'overview': ''},
      'api.themoviedb.org/3/movie/129': {'overview': ' 千尋は十歳の少女。\n'},
    });
    final finder = CoverFinder(client: sites.client);
    final paths =
        CoverFinder.tmdbPaths('anime', {'tmdb_movie': '129', 'tmdb_tv': '9'});
    expect(paths, ['tv/9', 'movie/129']);
    final found = await finder.overview(paths, tmdbKey: 'k');
    expect(found!.text, '千尋は十歳の少女。');
    expect(found.page, 'https://www.themoviedb.org/movie/129');
    expect(sites.requests.map((e) => e.url.queryParameters['language']),
        ['ja-JP', 'ja-JP']);
    expect(await finder.overview(['tv/9'], tmdbKey: 'k'), isNull);
    // a key refused isn't that there is none, and isn't sent again
    sites.refusing = {'api.themoviedb.org'};
    for (var i = 0; i < 2; i++) {
      await expectLater(
          finder.overview(['tv/9'], tmdbKey: 'k'), throwsStateError);
    }
    expect(sites.requests, hasLength(4));
  });

  test('without a key TMDB is not asked', () async {
    final sites = _Sites(_tmdb);
    final cover = await CoverFinder(client: sites.client)
        .find('Q155653', 'movie', {'tmdb_movie': '129'});
    expect(cover, isNull);
    expect(sites.hosts, ['query.wikidata.org']);
  });

  test('a series by its number on TVmaze', () async {
    final sites = _Sites(_tvmaze, claims: {
      'Q1': {
        'P8600': ['69956'],
      },
    });
    final cover =
        await CoverFinder(client: sites.client).find('Q1', 'anime', {});
    expect(cover!.source, coverTvmaze);
    expect(cover.page, 'https://www.tvmaze.com/shows/69956/frieren');
  });

  test('a film is not looked for on TVmaze', () async {
    final sites = _Sites(_tvmaze, claims: {
      'Q1': {
        'P8600': ['69956'],
      },
    });
    expect(await CoverFinder(client: sites.client).find('Q1', 'movie', {}),
        isNull);
    expect(sites.hosts, ['query.wikidata.org']);
  });

  test('an old film by its free poster, the plain one', () async {
    final sites = _Sites({
      'commons.wikimedia.org/wiki/Special:FilePath/Rashomon%20poster.jpg':
          'rashomon',
    }, claims: {
      'Q2': {
        'P3383': [
          'http://commons.wikimedia.org/wiki/Special:FilePath/Rashomon%20%28US%20poster%29.jpg',
          'http://commons.wikimedia.org/wiki/Special:FilePath/Rashomon%20poster.jpg',
        ],
      },
    });
    final cover =
        await CoverFinder(client: sites.client).find('Q2', 'movie', {});
    expect(cover!.source, coverCommons);
    expect(cover.page,
        'https://commons.wikimedia.org/wiki/File:Rashomon%20poster.jpg');
  });

  test('works asked for at once are one question to Wikidata', () async {
    final sites = _Sites({});
    final finder = CoverFinder(client: sites.client);
    await Future.wait([
      for (final item in ['Q1', 'Q2', 'Q3']) finder.find(item, 'movie', {}),
    ]);
    expect(sites.hosts, ['query.wikidata.org']);
    expect(sites.requests.single.url.queryParameters['query'],
        contains('wd:Q1 wd:Q2 wd:Q3'));
  });

  test('out of reach is not the same as none, and waits', () async {
    var now = DateTime(2026, 12, 22);
    final sites = _Sites({})..status = 503;
    final finder = CoverFinder(client: sites.client, clock: () => now);
    await expectLater(finder.find('Q1', 'movie', {}), throwsStateError);
    sites.status = 200;
    await expectLater(finder.find('Q1', 'movie', {}), throwsStateError);
    expect(sites.requests, hasLength(1));
    now = now.add(const Duration(seconds: 61));
    expect(await finder.find('Q1', 'movie', {}), isNull);
  });

  test('a wrong key still gives the others', () async {
    final sites = _Sites(_tvmaze)..refusing = {'api.themoviedb.org'};
    final finder = CoverFinder(client: sites.client);
    final cover = await finder.find(
        'Q1', 'anime', {'tmdb_tv': '209867', 'tvmaze': '69956'},
        tmdbKey: 'wrong');
    expect(cover!.source, coverTvmaze);
  });

  test('a wrong key is told, and not sent again', () async {
    final sites = _Sites({
      ..._tmdb,
      'api.themoviedb.org/3/configuration': {'images': {}},
    });
    final finder = CoverFinder(client: sites.client);
    expect(await finder.takesKey('good'), isTrue);
    sites.refusing = {'api.themoviedb.org'};
    expect(await finder.takesKey('wrong'), isFalse);
    sites.requests.clear();
    // none, rather than unknown, so it isn't asked again each minute
    expect(
        await finder.find('Q1', 'movie', {'tmdb_movie': '129'},
            tmdbKey: 'wrong'),
        isNull);
    expect(sites.hosts, ['query.wikidata.org']);
  });

  test('an answer too large for a poster is not kept', () async {
    final sites = _Sites({
      ..._tvmaze,
      'static.tvmaze.com/uploads/1.jpg': 'x' * (8 * 1024 * 1024 + 1),
    });
    expect(
        await CoverFinder(client: sites.client)
            .find('Q1', 'anime', {'tvmaze': '69956'}),
        isNull);
  });

  test('IDs that are not plain are not put in addresses', () async {
    final sites = _Sites({});
    await CoverFinder(client: sites.client).find(
        'Q1', 'anime', {'tvmaze': '../people/1', 'tmdb_tv': '1/images'},
        tmdbKey: 'key');
    expect(sites.hosts, ['query.wikidata.org']);
  });
}
