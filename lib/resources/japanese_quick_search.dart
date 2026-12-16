import 'dart:convert';

import 'package:http/http.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';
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
  final DateTime Function() _now;
  DateTime? _last;
  final _cache = <Uri, List<NDLSearchResult>>{};

  Future<List<NDLSearchResult>> search(String text, NDLSearchMode mode) async {
    if (mode == NDLSearchMode.fuzzy) return const [];
    final query = SearchQuery.parse(text);
    if (foldTitle(query.core).isEmpty) return const [];
    final term = query.volume == null
        ? query.normalized
        : '${query.core} ${query.volume}';
    final uri = Uri.parse('${OpenLibraryService.baseUrl}/search.json').replace(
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
    if (_last != null && now.difference(_last!) < const Duration(seconds: 1)) {
      return const [];
    }
    _last = now;
    final client = _client ?? Client();
    try {
      final response = await client.get(uri, headers: {
        'User-Agent': 'Yomigoro (https://github.com/sora-grayscale/yomigoro)',
      }).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return const [];
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final books = _editions(data['docs'] as List).toList();
      _cache[uri] = books;
      if (_cache.length > 10) _cache.remove(_cache.keys.first);
      return _matches(books, query, mode);
    } catch (_) {
      // Preview availability must not affect the main search.
      return const [];
    } finally {
      if (_client == null) client.close();
    }
  }

  List<NDLSearchResult> _matches(
      List<NDLSearchResult> books, SearchQuery query, NDLSearchMode mode) {
    final words =
        query.tokens.map(foldTitle).where((s) => s.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    return books
        .where((book) {
          final title = foldTitle(book.title);
          final authors = book.authors.map(foldTitle);
          if (query.volume != null &&
              !RegExp('(^|[^0-9])${query.volume}([^0-9]|\$)')
                  .hasMatch(foldWidth(book.title))) {
            return false;
          }
          if (query.volumeLabel != null &&
              !title.contains(query.volumeLabel!)) {
            return false;
          }
          return words.every((word) =>
              (mode != NDLSearchMode.author && title.contains(word)) ||
              (mode != NDLSearchMode.title &&
                  authors.any((a) => a.contains(word))));
        })
        .take(3)
        .toList();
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
            title: title, authors: authors, isbn: isbns.single);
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
