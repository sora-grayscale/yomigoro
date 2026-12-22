import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:openreads/core/helpers/ndl_ranking.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// Result of a lookup that tells "not found" apart from "can't be reached".
class BookLookupResult {
  const BookLookupResult.found(NDLSearchResult this.book, {this.moreDetails})
      : failed = false;
  const BookLookupResult.notFound()
      : book = null,
        moreDetails = null,
        failed = false;
  const BookLookupResult.failed()
      : book = null,
        moreDetails = null,
        failed = true;

  final NDLSearchResult? book;

  // a slower source that may still add e.g. the number of pages to the book
  final Future<NDLSearchResult?>? moreDetails;

  // timeout, no connection, limited requests or an unexpected response
  final bool failed;
}

/// What a keyword search asks NDL Search for
class NDLSearchParams {
  const NDLSearchParams({this.title, this.creator, this.any});

  final String? title;
  final String? creator;
  // every field, for a search that found nothing otherwise
  final String? any;

  String get query => [
        if (title != null) 'title=${Uri.encodeQueryComponent(title!)}',
        if (creator != null) 'creator=${Uri.encodeQueryComponent(creator!)}',
        if (any != null) 'any=${Uri.encodeQueryComponent(any!)}',
      ].join('&');

  @override
  String toString() => query;
}

/// How a keyword search is made: the general search tries the title, then
/// the author, then parts of the title; the others only one way
enum NDLSearchMode { general, title, author, fuzzy }

/// What a keyword search is doing while the user waits
class NDLSearchStatus {
  const NDLSearchStatus.searching() : this._(false, null, null);
  const NDLSearchStatus.searchingAuthor() : this._(true, null, null);
  const NDLSearchStatus.waiting({
    required Duration retryIn,
    required int attempt,
  }) : this._(false, retryIn, attempt);
  const NDLSearchStatus._(this.byAuthor, this.retryIn, this.attempt);

  final bool byAuthor;

  /// NDL Search limited the requests, the search goes on after this
  final Duration? retryIn;
  final int? attempt;
}

/// Lets a search be stopped when the user starts another one
class NDLSearchToken {
  bool _cancelled = false;
  Client? _client;
  final _whenCancelled = Completer<void>();

  bool get cancelled => _cancelled;
  Future<void> get whenCancelled => _whenCancelled.future;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _whenCancelled.complete();
    // the request in progress too, so the next search doesn't wait for it
    _client?.close();
  }
}

/// The results of a keyword search, best first
class NDLRankedSearch {
  const NDLRankedSearch({
    required this.items,
    required this.total,
    this.next,
    this.truncated = false,
  });

  final List<NDLScoredResult> items;

  /// How many books NDL Search found for [next]
  final int total;

  /// The request whose next results are shown when scrolling down
  final NDLSearchParams? next;

  /// More results than can be ranked, so the book can be missing: the
  /// user can add the author or the volume
  final bool truncated;
}

/// Looks up Japanese books in NDL Search (National Diet Library, Japan),
/// which has much better coverage of them than Open Library.
/// https://ndlsearch.ndl.go.jp/help/api
class NDLSearchService {
  NDLSearchService({
    Client? client,
    this.timeout = const Duration(seconds: 20),
    this.searchTimeout = const Duration(seconds: 75),
    this.backoff = const [
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ],
    this.minSpacing = const Duration(seconds: 1),
    Future<void> Function(Duration)? delay,
    DateTime Function()? clock,
    Random? random,
  })  : _client = client,
        _delay = delay ?? ((d) => Future.delayed(d)),
        _now = clock ?? DateTime.now,
        _random = random ?? Random();

  static const baseUrl = 'https://ndlsearch.ndl.go.jp';

  // the completed national bibliography and the records of new books,
  // which are added there about 4 days after the library receives them
  static const _dataProviders = 'iss-ndl-opac-national iss-ndl-opac-inprocess';

  /// Results ranked at once; NDL Search returns at most 500 for a search
  static const blockSize = 100;

  /// The most results NDL Search gives for a search
  static const maxResults = 500;

  final Client? _client;

  // the first search of an ISBN can take tens of seconds
  final Duration timeout;

  // NDL Search answers a slow search itself after 60 seconds (with 429),
  // so the app waits a bit longer instead of abandoning it
  final Duration searchTimeout;

  // NDL Search answers 429 when it limits requests; the app waits longer
  // each time before trying again
  final List<Duration> backoff;

  // between two requests, as NDL Search limits requests at once
  final Duration minSpacing;

  final Future<void> Function(Duration) _delay;
  final DateTime Function() _now;
  final Random _random;

  /// ISBNs with the Japanese registration group (978-4 or 4)
  static bool isJapaneseISBN(String isbn) =>
      normalizeISBN(isbn)?.startsWith('9784') ?? false;

  /// The cover of a Japanese book as NDL Search shows it, 195 x 285 px:
  /// smaller than Hanmoto's and Open Library's, but there for most books
  /// of the last decades. 404 when there is none.
  static String thumbnailUrl(String isbn) =>
      '$baseUrl/thumbnail/${normalizeISBN(isbn) ?? isbn}.jpg';

  /// NDL Search sends its thumbnails only to a page of its own: a request
  /// without this header gets 403
  static const thumbnailReferer = '$baseUrl/';

  /// The headers a cover at [url] is got with
  static Map<String, String> coverHeaders(String url) =>
      url.startsWith('$baseUrl/thumbnail/')
          ? const {'Referer': thumbnailReferer}
          : const {};

  /// Whether the text has Japanese characters (kana or kanji),
  /// so it's searched in NDL Search instead of Open Library.
  static bool isJapaneseQuery(String text) =>
      RegExp(r'[぀-ヿ㐀-鿿ｦ-ﾟ]').hasMatch(text);

  /// Returns null if the book isn't found or NDL Search can't be reached,
  /// so the caller can fall back to Open Library.
  Future<NDLSearchResult?> getBookByISBN({required String isbn}) async =>
      (await lookupISBN(isbn: isbn)).book;

  Future<BookLookupResult> lookupISBN({required String isbn}) async {
    final uri = Uri.parse(
      '$baseUrl/api/opensearch?isbn=${Uri.encodeQueryComponent(isbn)}'
      '&dpid=${Uri.encodeComponent(_dataProviders)}&cnt=10',
    );

    try {
      final response = await _getWithRetry(uri, timeout);

      if (response.statusCode != 200) return const BookLookupResult.failed();

      // the body is UTF-8, even if the response doesn't say so
      final book = ndlSearchResultFromXml(
        utf8.decode(response.bodyBytes),
        isbn: isbn,
      );

      return book != null
          ? BookLookupResult.found(book)
          : const BookLookupResult.notFound();
    } catch (e) {
      return const BookLookupResult.failed();
    }
  }

  /// A keyword search, best results first. NDL Search sorts by the reading
  /// of the title, so the app ranks the results and tries the title, the
  /// author and parts of the title in turn (3 requests at most).
  /// Returns null if NDL Search can't be reached.
  Future<NDLRankedSearch?> searchBooks({
    required String query,
    NDLSearchMode mode = NDLSearchMode.general,
    void Function(List<NDLScoredResult>)? onPreview,
    void Function(NDLSearchStatus status)? onStatus,
    NDLSearchToken? token,
  }) async {
    if (token?.cancelled == true) return null;
    final key = '${identityHashCode(_client)} $mode $query';
    final cached = _ranked.remove(key);
    if (cached != null && _now().difference(cached.at) < _answersFor) {
      _ranked[key] = cached;
      return cached.search;
    }
    // A result is only as fresh as its oldest page.
    var oldest = _now();
    final parsed = SearchQuery.parse(query);
    if (parsed.core.isEmpty) {
      return const NDLRankedSearch(items: [], total: 0);
    }

    const budget = 3;
    var requests = 0;
    var reached = false;
    // a request NDL Search didn't answer (not one that found nothing)
    var failed = false;
    final merged = <String, NDLSearchResult>{};
    NDLSearchParams? next;
    var total = 0;

    // Merging only appends new books. Reuse the ordering for all checks
    // and the final result until the next page adds a book.
    List<NDLScoredResult> ordered = const [];
    List<NDLScoredResult> ranked() {
      if (ordered.length != merged.length) {
        ordered =
            List.unmodifiable(rankNDLResults(merged.values.toList(), parsed));
      }
      return ordered;
    }

    // adds the results of a request, [keep] says which ones
    Future<NDLSearchPage?> run(
      NDLSearchParams params, {
      bool byAuthor = false,
      bool Function(NDLSearchResult result)? keep,
      int block = 1,
      int count = blockSize,
    }) async {
      if (token?.cancelled == true || requests >= budget) return null;
      // Let the reader open a candidate while a follow-up request runs.
      if (ordered.isNotEmpty && ordered.first.base > 0) {
        onPreview?.call(ordered);
      }
      requests++;
      final status = byAuthor
          ? const NDLSearchStatus.searchingAuthor()
          : const NDLSearchStatus.searching();
      onStatus?.call(status);
      final page = await _searchPage(
          params, block, onStatus, token, status, count, (at) {
        if (at.isBefore(oldest)) oldest = at;
      });
      if (page == null) {
        if (token?.cancelled != true) failed = true;
        return null;
      }
      reached = true;
      for (final result in page.items) {
        if (keep != null && !keep(result)) continue;
        merged.putIfAbsent(resultKey(result), () => result);
      }
      return page;
    }

    NDLRankedSearch? done({bool truncated = false}) {
      if (!reached || token?.cancelled == true) return null;
      final result = NDLRankedSearch(
        items: ranked(),
        total: total,
        next: next,
        truncated: truncated,
      );
      if (!failed) {
        _ranked[key] = _RankedAnswer(result, oldest);
        if (_ranked.length > 10) _ranked.remove(_ranked.keys.first);
      }
      return result;
    }

    // the request scrolling continues with: the first with results, or
    // one with the author, which is more precise
    void primary(NDLSearchParams params, NDLSearchPage? page) {
      if (page == null || page.totalResults == 0) return;
      if (next == null || total == 0 || params.creator != null) {
        next = params;
        total = page.totalResults;
      }
    }

    // a book with the title, unless the query is the name of an author
    // whose books were found (a book titled 司馬遼太郎 is about him)
    bool found() {
      final results = ranked();
      return hasStrongMatch(results, parsed) &&
          !results.any((s) => s.kind == NDLMatchKind.creator);
    }

    if (mode == NDLSearchMode.author) {
      final params = NDLSearchParams(creator: parsed.normalized);
      primary(params, await run(params, byAuthor: true));
      return done();
    }

    if (mode == NDLSearchMode.fuzzy) {
      final fragments = searchFragments(parsed.core);
      final params = fragments != null
          ? NDLSearchParams(title: fragments)
          : NDLSearchParams(any: parsed.normalized);
      primary(params, await run(params));
      return done();
    }

    // 1. the title with the volume number, which NDL Search matches with
    // the volume ("葬送のフリーレン 13"; not "13巻")
    final volume = parsed.volume;
    if (volume != null) {
      final params = NDLSearchParams(title: '${parsed.core} $volume');
      primary(params, await run(params));
      if (found()) return done();
    }

    // 2. the title
    final byTitle = NDLSearchParams(title: parsed.core);
    final titlePage = await run(byTitle);
    if (titlePage != null && titlePage.totalResults > 0) {
      next = byTitle;
      total = titlePage.totalResults;
    }
    if (found()) return done();

    // a title in hiragana with the particles as they sound, as NDL Search
    // has readings: "よるはみじかし" is found as "よるわみじかし"
    final spoken = spokenKana(parsed.core);
    if (titlePage != null && titlePage.totalResults == 0 && spoken != null) {
      final params = NDLSearchParams(title: spoken);
      primary(params, await run(params));
      if (found()) return done();
    }

    // the other spelling with っ: "坊ちゃん" finds 181 books, none of them
    // 坊っちゃん. 坊っちゃん has 417, ordered by the reading of the title,
    // the book itself past the first 100: up to the 500 NDL Search gives
    // are asked for at once and ranked with the others.
    final variant = sokuonVariant(parsed.core);
    if (variant != null && !failed) {
      final params = NDLSearchParams(title: variant);
      final page = await run(params, count: maxResults);
      primary(params, page);
      // all of them are shown, there's nothing more to scroll to
      if (page != null && next == params && page.totalResults <= maxResults) {
        next = null;
      }
      if (found()) return done();
    }

    // NDL Search didn't answer: the user can try again rather than see
    // fewer books than there are (answers so far are kept for a while)
    if (failed) return null;

    final tooMany = titlePage != null && titlePage.totalResults > blockSize;

    // the rest of the books with the title, up to the 500 NDL Search
    // gives, asked for at once and ranked with the first ones
    Future<NDLRankedSearch?> rankAll(NDLSearchPage page) async {
      final all = min(page.totalResults, maxResults);
      final rest = await run(byTitle, block: 2, count: all - blockSize);
      if (failed) return null;
      if (rest == null) return done(truncated: true);
      // everything is shown at once, there's nothing to scroll to
      next = null;
      return done(truncated: page.totalResults > maxResults);
    }

    if (mode == NDLSearchMode.title && tooMany) return rankAll(titlePage);

    if (mode == NDLSearchMode.general) {
      final tokens = parsed.tokens;

      // 3. the name of an author whose books the title search found
      if (ranked().any((s) => s.kind == NDLMatchKind.creator)) {
        final params = NDLSearchParams(creator: parsed.core);
        primary(params, await run(params, byAuthor: true));
        return failed ? null : done();
      }

      // 4. title and author in one box: "こころ 夏目漱石"
      if (tokens.length > 1) {
        final names = _likelyNames(tokens, merged.values);
        var tried = 0;
        for (final name in names) {
          final others = tokens.where((t) => t != name).join(' ');
          if (others.isEmpty) continue;
          if (tried++ == 2) break;
          final params = NDLSearchParams(title: others, creator: name);
          final page = await run(params, byAuthor: true);
          if (failed) return null;
          if (page != null && page.totalResults > 0) {
            primary(params, page);
            break;
          }
        }
        return done(truncated: tooMany);
      }

      // 5. more books with the title than in the first answer, e.g.
      // 羅生門: NDL Search orders them by the reading of the title, so the
      // book itself can be far down. The rest, up to the 500 NDL Search
      // gives, is asked for at once and ranked with the first ones; with
      // more than that the user can add the author or the volume.
      if (tooMany) return rankAll(titlePage);

      // 6. a short query can be the name of an author; only books by
      // someone of that name are kept, not e.g. 鎌倉国宝館 for 国宝.
      // Scrolling doesn't continue with it, its other books aren't kept.
      if (tokens.length == 1 && parsed.core.runes.length <= 8) {
        await run(
          NDLSearchParams(creator: parsed.core),
          byAuthor: true,
          keep: (r) => scoreNDLResult(r, parsed).kind == NDLMatchKind.creator,
        );
        if (failed) return null;
      }
    }

    // 7. parts of the title that are likely spelled right. With three or
    // more, one of them may be misspelled ("賢者の意志"): without the last
    // one, then without the first (fewer words find the same books and
    // more, so all of them needn't be tried first; the title search has
    // used one of the three requests)
    if (!ranked().any((s) => s.base > 0)) {
      final fragments = searchFragmentList(parsed.core);
      final tries = fragments.length >= 3
          ? [
              fragments.sublist(0, fragments.length - 1),
              fragments.sublist(1),
            ]
          : [if (fragments.isNotEmpty) fragments];
      for (final parts in tries) {
        final params = NDLSearchParams(title: parts.join(' '));
        final page = await run(params);
        if (failed) return merged.isEmpty ? null : done(truncated: tooMany);
        primary(params, page);
        if (page != null && page.totalResults > 0) break;
      }
    }

    return done(truncated: tooMany);
  }

  /// The same book in two requests is shown once
  static String resultKey(NDLSearchResult r) =>
      (r.isbn == null ? null : normalizeISBN(r.isbn!)) ??
      r.isbn ??
      [
        r.title,
        r.subtitle,
        r.authors.join(','),
        r.publicationYear,
        r.volume,
        r.edition,
        r.publisher
      ].join('/');

  /// The [block]th 100 results of a search (from 1), ranked among
  /// themselves, for scrolling past the first ones. Null if NDL Search
  /// can't be reached.
  Future<List<NDLScoredResult>?> searchMore({
    required String query,
    required NDLSearchParams params,
    required int block,
    NDLSearchToken? token,
  }) async {
    final page = await _searchPage(params, block, null, token);
    if (page == null) return null;
    return rankNDLResults(page.items, SearchQuery.parse(query));
  }

  Future<NDLSearchPage?> _searchPage(
    NDLSearchParams params,
    int block,
    void Function(NDLSearchStatus status)? onStatus,
    NDLSearchToken? token, [
    NDLSearchStatus status = const NDLSearchStatus.searching(),
    int count = blockSize,
    void Function(DateTime)? onAnswer,
  ]) async {
    final uri = Uri.parse(
      '$baseUrl/api/opensearch?${params.query}'
      '&dpid=${Uri.encodeComponent(_dataProviders)}&mediatype=books'
      '&cnt=$count&idx=${(block - 1) * blockSize + 1}',
    );

    try {
      final request = _getWithRetry(
        uri,
        searchTimeout,
        onStatus: onStatus,
        token: token,
        status: status,
      );
      // A queued request or one shared with another caller may still
      // be running when the user taps cancel.
      final response = token == null
          ? await request
          : await Future.any<Response?>([
              request,
              token._whenCancelled.future.then<Response?>((_) => null),
            ]);
      if (response == null || response.statusCode != 200) return null;

      final answer = _answers[_cacheKey(uri)];
      if (answer != null) onAnswer?.call(answer.at);

      // up to 500 books are about a megabyte of XML: read apart from the
      // screen so it doesn't stop
      final body = response.bodyBytes;
      if (body.length > 256 * 1024) return await compute(_readPage, body);
      return ndlSearchPageFromXml(utf8.decode(body));
    } catch (e) {
      return null;
    }
  }

  // the words of the query that are likely the name of an author: one
  // that the books found have as a creator, else one in kanji of 2 to 6
  // characters (the last one first), else the last word
  static List<String> _likelyNames(
    List<String> tokens,
    Iterable<NDLSearchResult> found,
  ) {
    final confirmed = tokens.where((t) {
      final name = foldTitle(t);
      return found.any((r) => r.creatorKeys.any((c) => foldTitle(c) == name));
    });
    final kanji = tokens.reversed.where(
      (t) => RegExp(r'^[㐀-鿿々]{2,6}$').hasMatch(t),
    );
    final names = <String>[
      ...confirmed,
      ...kanji,
      tokens.last,
      tokens.first,
    ];
    return names.toSet().toList();
  }

  /// Books with the title by the author published since [from]
  /// ("2024" or "2024-10"), e.g. the new volumes of a series.
  /// Returns null if NDL Search can't be reached for any page of them.
  Future<List<NDLSearchResult>?> searchSince({
    required String title,
    required String creator,
    String? from,
    int count = 100,
    int maxPages = 2,
  }) async {
    final items = <NDLSearchResult>[];
    for (var page = 0; page < maxPages; page++) {
      // one request at a time, NDL Search limits simultaneous requests
      final result = await _searchSincePage(
        title: title,
        creator: creator,
        from: from,
        count: count,
        index: page * count + 1,
      );
      // a page missing could leave out the very volume looked for: the
      // search counts as not done, not as done with fewer books
      if (result == null) return null;

      items.addAll(result.items);
      // sorted by title, so a long series can be on the next page
      if (result.totalResults <= (page + 1) * count) break;
    }
    return items;
  }

  Future<NDLSearchPage?> _searchSincePage({
    required String title,
    required String creator,
    required String? from,
    required int count,
    required int index,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/opensearch?title=${Uri.encodeQueryComponent(title)}'
      '&creator=${Uri.encodeQueryComponent(creator)}'
      '${from != null ? '&from=${Uri.encodeQueryComponent(from)}' : ''}'
      '&dpid=${Uri.encodeComponent(_dataProviders)}&mediatype=books'
      '&cnt=$count&idx=$index',
    );

    try {
      final response = await _getWithRetry(uri, searchTimeout);
      if (response.statusCode != 200) return null;

      return ndlSearchPageFromXml(utf8.decode(response.bodyBytes));
    } catch (e) {
      return null;
    }
  }

  // Every request to NDL Search goes through one queue, one at a time and
  // a moment apart: NDL Search limits requests at once (429). The same
  // request sent again, e.g. by tapping search twice, waits for the first
  // one, and the last answers are kept for a while.
  static Future<void> _queue = Future.value();
  static DateTime _lastRequest = DateTime.fromMillisecondsSinceEpoch(0);
  static final _inFlight = <String, Future<Response>>{};
  static final _ranked = <String, _RankedAnswer>{};
  static final _answers = <String, _Answer>{};
  static const _answersKept = 30;
  // e.g. a book NDL Search didn't have yet can be there later
  static const _answersFor = Duration(minutes: 10);

  @visibleForTesting
  static void resetForTesting() {
    _queue = Future.value();
    _lastRequest = DateTime.fromMillisecondsSinceEpoch(0);
    _inFlight.clear();
    _answers.clear();
    _ranked.clear();
  }

  // answers to a test client aren't shared with other clients
  String _cacheKey(Uri uri) => '${identityHashCode(_client)} $uri';

  Future<Response> _getWithRetry(
    Uri uri,
    Duration timeout, {
    void Function(NDLSearchStatus status)? onStatus,
    NDLSearchToken? token,
    NDLSearchStatus status = const NDLSearchStatus.searching(),
  }) async {
    final key = _cacheKey(uri);
    final answer = _answers.remove(key);
    if (answer != null && _now().difference(answer.at) < _answersFor) {
      _answers[key] = answer;
      return answer.response;
    }

    // a request someone else sent: wait for its answer, or when it was
    // cancelled, join the one sent again or send it again
    for (var inFlight = _inFlight[key];
        inFlight != null;
        inFlight = _inFlight[key]) {
      try {
        return await inFlight;
      } on _Cancelled {
        if (token?.cancelled == true) rethrow;
        if (identical(_inFlight[key], inFlight)) _inFlight.remove(key);
      }
    }

    final future = _getLimited(uri, timeout, onStatus, token, status);
    _inFlight[key] = future;
    try {
      final response = await future;
      if (response.statusCode == 200) {
        _answers[key] = _Answer(response, _now());
        while (_answers.length > _answersKept) {
          _answers.remove(_answers.keys.first);
        }
      }
      return response;
    } finally {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    }
  }

  Future<Response> _getLimited(
    Uri uri,
    Duration timeout,
    void Function(NDLSearchStatus status)? onStatus,
    NDLSearchToken? token,
    NDLSearchStatus status,
  ) async {
    // 429s that NDL Search sent at once, and whether a slow one was
    // asked again
    var limited = 0;
    var slowRetried = false;
    while (true) {
      // how long NDL Search took, not the time in the queue
      var took = Duration.zero;
      final Response response;
      try {
        response = await _queued(token, () async {
          final started = _now();
          try {
            return await _get(uri, timeout, token);
          } finally {
            took = _now().difference(started);
          }
        });
      } catch (e) {
        // a request stopped by closing its client fails as anything else
        if (token?.cancelled == true) throw const _Cancelled();
        rethrow;
      }
      if (response.statusCode != 429) return response;

      // a 429 after a long wait is NDL Search's own timeout of a slow
      // search, which is usually ready when asked again
      final slow = took >= const Duration(seconds: 30);
      if (slow ? slowRetried : limited >= backoff.length) return response;
      if (token?.cancelled == true) throw const _Cancelled();

      final wait = slow
          ? const Duration(seconds: 2)
          : _retryAfter(response) ?? _jittered(backoff[limited]);
      if (slow) {
        slowRetried = true;
      } else {
        limited++;
        onStatus?.call(NDLSearchStatus.waiting(
          retryIn: wait,
          attempt: limited,
        ));
      }
      if (kDebugMode) {
        debugPrint('NDL Search 429 after ${took.inMilliseconds} ms, '
            'retry ${slow ? 'slow' : limited} in ${wait.inSeconds} s: $uri');
      }
      // stopping the search stops the wait too
      await Future.any([
        _delay(wait),
        if (token != null) token._whenCancelled.future,
      ]);
      if (token?.cancelled == true) throw const _Cancelled();
      onStatus?.call(status);
    }
  }

  Duration? _retryAfter(Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    if (seconds == null || seconds < 0 || seconds > 120) return null;
    return Duration(seconds: seconds);
  }

  // ±20 %, so requests of several phones don't come back at once
  Duration _jittered(Duration duration) => Duration(
        milliseconds:
            (duration.inMilliseconds * (0.8 + 0.4 * _random.nextDouble()))
                .round(),
      );

  Future<Response> _queued(
    NDLSearchToken? token,
    Future<Response> Function() request,
  ) {
    final result = Completer<Response>();
    final previous = _queue;
    final done = Completer<void>();
    _queue = done.future;

    previous.whenComplete(() async {
      try {
        // a stopped search sends nothing and doesn't hold up the next one
        if (token?.cancelled == true) throw const _Cancelled();
        final since = _now().difference(_lastRequest);
        // (a clock set back makes it negative: no need to wait then)
        if (!since.isNegative && since < minSpacing) {
          await _delay(minSpacing - since);
        }
        if (token?.cancelled == true) throw const _Cancelled();
        try {
          result.complete(await request());
        } finally {
          _lastRequest = _now();
        }
      } catch (e, stack) {
        result.completeError(e, stack);
      } finally {
        done.complete();
      }
    });
    return result.future;
  }

  Future<Response> _get(Uri uri, Duration timeout, NDLSearchToken? token) {
    if (token?.cancelled == true) {
      return Future.error(const _Cancelled());
    }
    final injected = _client;
    if (injected != null) return injected.get(uri).timeout(timeout);

    // a client of its own, so a search can stop its request
    final client = Client();
    token?._client = client;
    return client.get(uri).timeout(timeout).whenComplete(() {
      if (token?._client == client) token?._client = null;
      client.close();
    });
  }
}

NDLSearchPage _readPage(Uint8List body) =>
    ndlSearchPageFromXml(utf8.decode(body));

class _Cancelled implements Exception {
  const _Cancelled();
}

class _Answer {
  _Answer(this.response, this.at);
  final Response response;
  final DateTime at;
}

class _RankedAnswer {
  _RankedAnswer(this.search, this.at);
  final NDLRankedSearch search;
  final DateTime at;
}
