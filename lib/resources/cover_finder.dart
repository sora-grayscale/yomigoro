import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/resources/wikidata_search.dart';

/// Where a cover is from: The Movie Database, Wikimedia Commons or TVmaze
const coverTmdb = 'tmdb', coverCommons = 'commons', coverTvmaze = 'tvmaze';

/// A cover found: the image, where it is from, and its page there, which
/// tells who made it
class FoundCover {
  const FoundCover(this.source, this.page, this.image);

  final String source;
  final String page;
  final Uint8List image;
}

/// What a work is about, in Japanese, and its page on TMDb
class FoundOverview {
  const FoundOverview(this.text, this.page);

  final String text;
  final String page;
}

/// Finds covers of works by their IDs on Wikidata and other sites; never
/// by title, which would give covers of other works, and nothing but the
/// ID is sent.
///
/// First the poster on TMDb, in Japanese when it has one, if there is a
/// key for it; else, for series, the poster on TVmaze; else a free
/// poster on Wikimedia Commons (P3383), which old films have. Neither of
/// the two needs a key.
class CoverFinder {
  CoverFinder({Client? client, DateTime Function()? clock})
      : _client = client,
        _now = clock ?? DateTime.now;

  static const _timeout = Duration(seconds: 15);
  // larger ones aren't posters
  static const _largest = 8 * 1024 * 1024;

  final Client? _client;
  Client? _owned;
  final DateTime Function() _now;
  // hosts not asked until then, after 429 or a server error
  final _paused = <String, DateTime>{};
  // what Wikidata has for the items asked, and those to ask next
  final _claims = <String, Map<String, List<String>>>{};
  Map<String, Completer<void>>? _asking;

  /// The cover of a work of Wikidata's [item], of [kind], with [ids] of
  /// other sites (external_ids); null when there is none anywhere. Throws
  /// when it couldn't be told, to be tried again later.
  Future<FoundCover?> find(String item, String kind, Map<Object?, Object?> ids,
      {String tmdbKey = ''}) async {
    String? id(String key) => _idOf(ids, key);

    Object? failure;
    // null when it fails, which is told if nothing else is found
    Future<T?> attempt<T>(Future<T> Function() ask) async {
      try {
        return await ask();
      } catch (error) {
        failure ??= error;
        return null;
      }
    }

    if (tmdbKey.isNotEmpty && tmdbKey != _refused) {
      for (final path in tmdbPaths(kind, ids)) {
        final cover = await attempt<FoundCover?>(() => _tmdb(path, tmdbKey));
        if (cover != null) return cover;
      }
    }

    final claims = await attempt(() => _claimsOf(item));
    Future<FoundCover?> tvmaze() async {
      final show = id('tvmaze') ?? _first(claims?['P8600']);
      final imdb = id('imdb') ?? _first(claims?['P345']);
      if (kind == diaryMovie || show == null && imdb == null) return null;
      return attempt<FoundCover?>(() => _tvmaze(show, imdb));
    }

    final posters = claims?['P3383'] ?? const <String>[];
    // the plain name rather than "… (US poster)"
    final poster = ([...posters]..sort((a, b) => a.length - b.length))
        .where((url) => _image.hasMatch(url));
    final found = await tvmaze() ??
        (poster.isEmpty
            ? null
            : await attempt<FoundCover?>(() => _commons(poster.first)));
    if (found == null && failure != null) throw failure!;
    return found;
  }

  static String? _idOf(Map<Object?, Object?> ids, String key) {
    final value = ids[key];
    return value is String && _plainId.hasMatch(value) ? value : null;
  }

  /// Where a work of [kind] is on TMDb, the likeliest first: its numbers
  /// are of films and series apart
  static List<String> tmdbPaths(String kind, Map<Object?, Object?> ids) {
    final movie = _idOf(ids, 'tmdb_movie');
    final tv = _idOf(ids, 'tmdb_tv');
    final paths = [
      if (movie != null) 'movie/$movie',
      if (tv != null) 'tv/$tv',
    ];
    return kind == diaryMovie ? paths : paths.reversed.toList();
  }

  /// What the work at [paths] is about, the first that has it in Japanese;
  /// null when none has. Throws when it couldn't be told, as when the key
  /// is refused.
  Future<FoundOverview?> overview(List<String> paths,
      {required String tmdbKey}) async {
    for (final path in paths) {
      final data = tmdbKey == _refused ? null : await _tmdbJson(path, tmdbKey);
      if (tmdbKey == _refused) throw StateError('The key is refused');
      final text = data?['overview'];
      if (text is String && text.trim().isNotEmpty) {
        return FoundOverview(text.trim(), 'https://www.themoviedb.org/$path');
      }
    }
    return null;
  }

  void close() {
    _owned?.close();
    _owned = null;
  }

  // IDs go into addresses
  static final _plainId = RegExp(r'^[A-Za-z0-9]+$');
  static final _image = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false);

  static String? _first(List<String>? values) =>
      values == null || values.isEmpty ? null : values.first;

  // a key TMDb said is wrong, not sent again
  String? _refused;

  /// Whether TMDb takes [key]; throws when it couldn't be asked
  Future<bool> takesKey(String key) async {
    _refused = null;
    await _tmdbJson('configuration', key);
    return _refused == null;
  }

  Future<FoundCover?> _tmdb(String path, String key) async {
    final data = await _tmdbJson(path, key);
    final poster = data?['poster_path'];
    if (poster is! String || !_posterPath.hasMatch(poster)) return null;
    final image = await _bytes(Uri.https('image.tmdb.org', '/t/p/w500$poster'));
    if (image == null) return null;
    return FoundCover(coverTmdb, 'https://www.themoviedb.org/$path', image);
  }

  Future<Map?> _tmdbJson(String path, String key) async {
    // a key of v3 is 32 hex digits, a token of v4 is longer
    final token = key.length > 40;
    try {
      return await _json(
        Uri.https('api.themoviedb.org', '/3/$path', {
          'language': 'ja-JP',
          if (!token) 'api_key': key,
        }),
        headers: {if (token) 'Authorization': 'Bearer $key'},
      );
    } on _Refused {
      _refused = key;
      return null;
    }
  }

  static final _posterPath = RegExp(r'^/[A-Za-z0-9_-]+\.(jpg|png|webp)$');

  Future<FoundCover?> _tvmaze(String? show, String? imdb) async {
    final data = await _json(show != null
        ? Uri.https('api.tvmaze.com', '/shows/$show')
        : Uri.https('api.tvmaze.com', '/lookup/shows', {'imdb': imdb!}));
    final images = data?['image'];
    if (images is! Map) return null;
    final url = Uri.tryParse('${images['original'] ?? images['medium']}');
    if (url == null || url.host != 'static.tvmaze.com') return null;
    final image = await _bytes(url.replace(scheme: 'https'));
    if (image == null) return null;
    final page = Uri.tryParse('${data!['url']}');
    return FoundCover(
        coverTvmaze,
        page != null && page.host == 'www.tvmaze.com'
            ? '$page'
            : 'https://www.tvmaze.com',
        image);
  }

  Future<FoundCover?> _commons(String url) async {
    // http://commons.wikimedia.org/wiki/Special:FilePath/Rashomon%20poster.jpg
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != 'commons.wikimedia.org') return null;
    final name = uri.pathSegments.last;
    final image = await _bytes(Uri.https('commons.wikimedia.org',
        '/wiki/Special:FilePath/$name', {'width': '500'}));
    if (image == null) return null;
    final page = Uri.https('commons.wikimedia.org', '/wiki/File:$name');
    return FoundCover(coverCommons, '$page', image);
  }

  /// P3383 (film poster), P8600 (TVmaze) and P345 (IMDb) of an item. Items
  /// asked for at once, as a screen of works does, go in one request.
  Future<Map<String, List<String>>> _claimsOf(String item) async {
    final known = _claims[item];
    if (known != null) return known;
    var asking = _asking;
    if (asking == null) {
      asking = _asking = {};
      scheduleMicrotask(() {
        final batch = _asking!;
        _asking = null;
        _askClaims(batch.keys.toList()).then((_) {
          for (final done in batch.values) {
            done.complete();
          }
        }, onError: (Object error) {
          for (final done in batch.values) {
            done.completeError(error);
          }
        });
      });
    }
    await (asking[item] ??= Completer<void>()).future;
    return _claims[item] ?? const {};
  }

  Future<void> _askClaims(List<String> items) async {
    final data = await _json(Uri.https('query.wikidata.org', '/sparql', {
      'query': 'SELECT ?item ?p ?v WHERE { '
          'VALUES ?item { ${items.map((id) => 'wd:$id').join(' ')} } '
          'VALUES ?p { wdt:P3383 wdt:P8600 wdt:P345 } ?item ?p ?v }',
      'format': 'json',
    }));
    final results = data?['results'];
    final rows = results is Map ? results['bindings'] : null;
    if (rows is! List) throw const FormatException('not an answer');
    final found = {for (final item in items) item: <String, List<String>>{}};
    String last(Object? of) =>
        of is Map ? '${of['value']}'.split('/').last : '';
    for (final row in rows) {
      if (row is! Map || row['v'] is! Map) continue;
      final value = '${(row['v'] as Map)['value']}';
      final property = last(row['p']);
      if (property != 'P3383' && !_plainId.hasMatch(value)) continue;
      found[last(row['item'])]?.putIfAbsent(property, () => []).add(value);
    }
    _claims.addAll(found);
  }

  Future<Map?> _json(Uri uri, {Map<String, String> headers = const {}}) async {
    final body = await _bytes(uri, headers: headers);
    if (body == null) return null;
    final data = jsonDecode(utf8.decode(body));
    return data is Map ? data : null;
  }

  /// What is at [uri], null when there is nothing (404); throws otherwise
  Future<Uint8List?> _bytes(Uri uri,
      {Map<String, String> headers = const {}}) async {
    final until = _paused[uri.host];
    if (until != null && _now().isBefore(until)) {
      throw StateError('${uri.host} is not asked for a while');
    }
    final client = _client ?? (_owned ??= Client());
    final request = Request('GET', uri)
      ..headers['User-Agent'] = WikidataSearch.userAgent
      ..headers.addAll(headers);
    final response = await client.send(request).timeout(_timeout);
    final status = response.statusCode;
    if (status == 200) return _read(response.stream).timeout(_timeout);
    // the rest isn't read, which lets the connection go
    unawaited(response.stream.listen(null).cancel());
    if (status == 404) return null;
    if (status == 401) throw _Refused();
    if (status == 429 || status >= 500) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      _paused[uri.host] =
          _now().add(Duration(seconds: (seconds ?? 60).clamp(10, 600)));
    }
    // no address, which may have the key
    throw StateError('${uri.host} answered $status');
  }

  /// The bytes of an answer, null once there are more than of a poster
  static Future<Uint8List?> _read(Stream<List<int>> stream) async {
    final bytes = BytesBuilder(copy: false);
    await for (final part in stream) {
      bytes.add(part);
      if (bytes.length > _largest) return null;
    }
    return bytes.takeBytes();
  }
}

class _Refused implements Exception {}
