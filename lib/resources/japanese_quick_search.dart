import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';
import 'package:openreads/core/helpers/search_text.dart';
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
    _owned?.close();
    _owned = null;
  }

  final DateTime Function() _now;
  final _last = <String, DateTime>{};
  final _cache = <Uri, List<NDLSearchResult>>{};

  // A reader often adds a volume to a series search. Only reuse books
  // from that title's Japan Search page, with a separate volume field.
  static Uri _japanUri(String term) => Uri.https('jpsearch.go.jp',
      '/api/item/search/bibnl-default', {'size': '10', 'keyword': term});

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

  Future<List<NDLSearchResult>> search(String text, NDLSearchMode mode,
      {bool japanSearch = false, NDLSearchToken? token}) async {
    if (mode == NDLSearchMode.fuzzy || token?.cancelled == true) {
      return const [];
    }
    final query = SearchQuery.parse(text);
    if (foldTitle(query.core).isEmpty) return const [];
    final term = query.volume == null
        ? query.normalized
        : '${query.core} ${query.volume}';
    final uri = japanSearch
        ? _japanUri(term)
        : Uri.parse('${OpenLibraryService.baseUrl}/search.json').replace(
            queryParameters: {
              'q': '$term language:jpn',
              'limit': '10',
              'fields':
                  'key,title,author_name,editions,editions.key,editions.title,editions.isbn,editions.language',
            },
          );
    final cached = _cache[uri];
    if (cached != null) return _matches(cached, query, mode);

    // Skip rather than queue a speculative lookup for a rapidly changing query.
    final now = _now();
    final last = _last[uri.host];
    if (last != null && now.difference(last) < const Duration(seconds: 1)) {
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
          .timeout(const Duration(seconds: 2), onTimeout: () {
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
