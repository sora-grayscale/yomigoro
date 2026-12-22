import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/core/helpers/ndl_ranking.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/model/japan_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/open_library_service.dart';

/// Small, optional first results while the national bibliography is busy.
/// Open Library groups translations under one work. Only use ISBNs from
/// the matching Japanese edition, never the work's list of all ISBNs.
class JapaneseQuickSearch {
  JapaneseQuickSearch({Client? client, DateTime Function()? clock})
      : _client = client,
        _now = clock ?? DateTime.now;

  final Client? _client;
  Client? _owned;
  // Keep connections alive between searches on this screen. An injected
  // client belongs to its caller.
  void close() {
    cancelPreview();
    _owned?.close();
    _owned = null;
  }

  final DateTime Function() _now;
  final _last = <String, DateTime>{};
  final _cache = <Uri, List<NDLSearchResult>>{};

  // A reader often adds a volume to a series search. Only reuse books
  // from that title's Japan Search page, with a separate volume field.
  static Uri _japanUri(String term, {bool volumes = false}) => Uri.https(
      'jpsearch.go.jp',
      '/api/item/search/bibnl-default',
      {'size': volumes ? '100' : '10', 'keyword': term});

  // The keyword search there doesn't narrow by a volume: of 薬屋のひとりごと
  // 3 it finds 93, the volume far down. So all of a series is asked for, 100
  // at most, some 30 KB compressed.
  static Uri _japanQuery(SearchQuery query) =>
      _japanUri(_term(query), volumes: query.hasVolume);

  /// Books by the title without the volume, when one was searched for with
  /// [search] and isn't among them: those of just that title, or else with
  /// it in theirs
  List<NDLSearchResult> seriesOf(SearchQuery query, NDLSearchMode mode) {
    if (!query.hasVolume ||
        (mode != NDLSearchMode.general && mode != NDLSearchMode.title)) {
      return const [];
    }
    final books = _matches(_cache[_japanQuery(query)] ?? const [],
        SearchQuery.parse(query.core), NDLSearchMode.title);
    final title = foldTitle(query.core);
    final same = [
      for (final book in books)
        if (foldTitle(book.title.split(RegExp(r'\s[:：]\s')).first) == title)
          book
    ];
    return same.isEmpty ? books : same;
  }

  /// Whether Japan Search answered [query]: finding nothing isn't the same
  /// as not being reached
  bool hasAnswer(SearchQuery query) => _cache.containsKey(_japanQuery(query));

  List<NDLSearchResult> cachedVolume(SearchQuery query, NDLSearchMode mode) {
    if (!query.hasVolume ||
        (mode != NDLSearchMode.general && mode != NDLSearchMode.title)) {
      return const [];
    }
    final series = _cache[_japanUri(query.core)];
    if (series == null) return const [];
    final title = foldTitle(query.core);
    return _matches(series, query, mode)
        .where((book) => book.volume != null && foldTitle(book.title) == title)
        .toList();
  }

  // Only titles are suggested while typing. Keep edition and volume identity
  // so tapping a suggestion can open that book without a second search.
  List<NDLSearchResult> titleSuggestions(String text,
      {Iterable<NDLSearchResult> recent = const []}) {
    final query = SearchQuery.parse(text);
    final books = <String, NDLSearchResult>{};
    for (final book in [
      ...recent.take(50),
      for (final entry in _cache.entries)
        if (entry.key.host == 'jpsearch.go.jp') ...entry.value,
    ]) {
      if (book.isbn != null) books.putIfAbsent(book.isbn!, () => book);
    }
    final matches = _matches(books.values.toList(), query, NDLSearchMode.title);
    return rankNDLResults(matches, query).take(6).map((s) => s.result).toList();
  }

  // An explicit search for the same URI can adopt a pending preview.
  // Refilter the raw page because general search also accepts author matches.
  _TitlePreview? _preview;

  void cancelPreview() {
    _preview?.token.cancel();
    _preview = null;
  }

  static const _spacing = Duration(seconds: 1);

  Duration get previewDelay {
    const debounce = Duration(milliseconds: 300);
    final last = _last['jpsearch.go.jp'];
    if (last == null) return debounce;
    final elapsed = _now().difference(last);
    if (elapsed.isNegative) return debounce;
    final remaining = _spacing - elapsed;
    return remaining > debounce ? remaining : debounce;
  }

  static String _term(SearchQuery query) =>
      query.volume == null ? query.normalized : '${query.core} ${query.volume}';

  Future<void> previewTitle(String text) async {
    cancelPreview();
    final token = NDLSearchToken();
    final uri = _japanQuery(SearchQuery.parse(text));
    final pending =
        search(text, NDLSearchMode.title, japanSearch: true, token: token);
    _preview = _TitlePreview(uri, token, pending);
    await pending;
    if (identical(_preview?.token, token)) _preview = null;
  }

  Future<List<NDLSearchResult>> search(String text, NDLSearchMode mode,
      {bool japanSearch = false,
      NDLSearchToken? token,
      // waits for its turn instead of being left out
      bool wait = false}) async {
    if (mode == NDLSearchMode.fuzzy || token?.cancelled == true) {
      return const [];
    }
    final query = SearchQuery.parse(text);
    if (foldTitle(query.core).isEmpty) return const [];
    final term = _term(query);
    final uri = japanSearch
        ? _japanQuery(query)
        : Uri.parse('${OpenLibraryService.baseUrl}/search.json').replace(
            queryParameters: {
              'q': '$term language:jpn',
              'limit': '10',
              'fields':
                  'key,title,author_name,editions,editions.key,editions.title,editions.isbn,editions.language',
            },
          );
    final preview = _preview;
    if (preview != null && uri == preview.uri) {
      _preview = null;
      if (token != null) {
        unawaited(token.whenCancelled.then((_) => preview.token.cancel()));
      }
      await preview.pending;
      if (token?.cancelled == true) return const [];
    }
    final cached = _cache[uri];
    if (cached != null) return _matches(cached, query, mode);

    // Skip rather than queue a speculative lookup for a rapidly changing query.
    var now = _now();
    var last = _last[uri.host];
    // another may have taken the turn waited for
    while (wait && last != null) {
      final left = _spacing - now.difference(last);
      if (left <= Duration.zero || left > _spacing) break;
      await Future<void>.delayed(left);
      if (token?.cancelled == true) return const [];
      now = _now();
      last = _last[uri.host];
    }
    if (last != null &&
        !now.isBefore(last) &&
        now.difference(last) < _spacing) {
      // A completed prefix may already contain the submitted title. Never
      // make the other catalogs wait for the Japan Search rate limit.
      if (japanSearch &&
          (mode == NDLSearchMode.general || mode == NDLSearchMode.title)) {
        return titleSuggestions(text);
      }
      return const [];
    }
    _last[uri.host] = now;
    final client = _client ?? (_owned ??= Client());
    final abort = Completer<void>();
    void stop() {
      if (!abort.isCompleted) abort.complete();
    }

    if (token != null) unawaited(token.whenCancelled.then((_) => stop()));
    try {
      final request = AbortableRequest('GET', uri, abortTrigger: abort.future)
        ..headers['User-Agent'] =
            'Yomigoro (https://github.com/sora-grayscale/yomigoro)';
      final response = await client
          .send(request)
          .then(Response.fromStream)
          .timeout(Duration(seconds: query.hasVolume ? 4 : 2), onTimeout: () {
        stop();
        throw TimeoutException('Search timed out');
      });
      if (token?.cancelled == true || response.statusCode != 200) {
        return const [];
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final books = japanSearch
          ? japanSearchBooks(data['list'] as List).toList()
          : _editions(data['docs'] as List).toList();
      _cache[uri] = books;
      if (_cache.length > 10) _cache.remove(_cache.keys.first);
      return _matches(books, query, mode);
    } catch (_) {
      // Preview availability must not affect the main search.
      return const [];
    }
  }

  List<NDLSearchResult> _matches(
      List<NDLSearchResult> books, SearchQuery query, NDLSearchMode mode) {
    final words =
        query.tokens.map(foldTitle).where((s) => s.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    return books.where((book) {
      final title = foldTitle(book.title);
      final authors = book.authors.map(foldTitle);
      final volume = book.volume ?? book.title;
      if (query.volume != null &&
          !RegExp('(^|[^0-9])${query.volume}([^0-9]|\$)')
              .hasMatch(foldWidth(volume))) {
        return false;
      }
      if (query.volumeLabel != null && !volume.contains(query.volumeLabel!)) {
        return false;
      }
      return words.every((word) =>
          (mode != NDLSearchMode.author && title.contains(word)) ||
          (mode != NDLSearchMode.title &&
              authors.any((a) => a.contains(word))));
    }).toList();
  }

  Iterable<NDLSearchResult> _editions(List works) sync* {
    final seen = <String>{};
    for (final work in works.whereType<Map>()) {
      final editions = work['editions'];
      if (editions is! Map || editions['docs'] is! List) continue;
      final authors = _strings(work['author_name']);
      if (authors.isEmpty) continue;
      for (final edition in (editions['docs'] as List).whereType<Map>()) {
        final title = edition['title'];
        if (title is! String ||
            !NDLSearchService.isJapaneseQuery(title) ||
            !_strings(edition['language']).contains('jpn')) {
          continue;
        }
        final isbns = _strings(edition['isbn'])
            .where(isISBN)
            .map(normalizeISBN)
            .whereType<String>()
            .where((s) => s.startsWith('9784'))
            .toSet();
        if (isbns.length != 1 || !seen.add(isbns.single)) continue;
        yield NDLSearchResult(
            title: title,
            authors: authors,
            creatorKeys: authors,
            isbn: isbns.single);
      }
    }
  }

  List<String> _strings(dynamic values) => values is List
      ? values
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList()
      : const [];
}

class _TitlePreview {
  _TitlePreview(this.uri, this.token, this.pending);
  final Uri uri;
  final NDLSearchToken token;
  final Future<List<NDLSearchResult>> pending;
}
