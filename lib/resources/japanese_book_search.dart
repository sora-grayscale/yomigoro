import 'dart:async';

import 'package:openreads/core/helpers/ndl_ranking.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/resources/title_names.dart';

/// One snapshot of the first page. NDL retains its own pagination cursor.
class JapaneseMatches {
  JapaneseMatches._(this.ndl, this.items, this.sources,
      {this.fullName, this.missingVolume = false});
  final NDLRankedSearch? ndl;
  final List<NDLScoredResult> items;
  // Only editions absent from NDL need the alternative source UI.
  final Map<String, String> sources;

  /// The title searched for instead of the short name typed
  final String? fullName;

  /// The volume asked for wasn't found: these are others of its series
  final bool missingVolume;

  static JapaneseMatches merge(
    SearchQuery query, {
    NDLRankedSearch? ndl,
    List<NDLScoredResult> preview = const [],
    List<NDLSearchResult> japan = const [],
    List<NDLSearchResult> open = const [],
    String? fullName,
    bool missingVolume = false,
  }) {
    final primary = ndl?.items ?? preview;
    if (japan.isEmpty && open.isEmpty) {
      return JapaneseMatches._(ndl, primary, const {}, fullName: fullName);
    }

    // Always merge in this order, regardless of network arrival order.
    final books = <String, NDLSearchResult>{};
    final sources = <String, String>{};
    final confirmations = <String, int>{};
    void add(Iterable<NDLSearchResult> results, [String? source]) {
      final seen = <String>{};
      for (final book in results) {
        final key = NDLSearchService.resultKey(book);
        if (!seen.add(key)) continue;
        final existing = books[key];
        if (existing == null) {
          books[key] = book;
          if (source != null) sources[key] = source;
        } else {
          books[key] = existing.mergedWith(book);
          if (existing.isbn != null) {
            confirmations.update(existing.isbn!, (n) => n + 1,
                ifAbsent: () => 1);
          }
        }
      }
    }

    add(primary.map((s) => s.result));
    add(japan, 'Japan Search');
    add(open, 'Open Library');
    final ranked = rankNDLResults(books.values.toList(), query,
        confirmations: confirmations);
    return JapaneseMatches._(ndl, ranked, sources,
        fullName: fullName, missingVolume: missingVolume);
  }
}

class JapaneseBookSearch {
  JapaneseBookSearch(this.ndl, this.quick, {this.names});
  final NDLSearchService ndl;
  final JapaneseQuickSearch quick;

  /// What short names stand for, null not to ask
  final TitleNames? names;

  // A cached NDL answer must not make the other editions disappear. Its
  // lifetime and expiry are controlled by the existing NDL result cache.
  final _combined = Expando<JapaneseMatches>();

  Future<JapaneseMatches?> search({
    required String text,
    required NDLSearchMode mode,
    required NDLSearchToken token,
    required void Function(NDLSearchStatus) onStatus,
    required void Function(JapaneseMatches) onPreview,
  }) async {
    var query = SearchQuery.parse(text);
    String? fullName;
    var japan = quick.cachedVolume(query, mode);
    List<NDLSearchResult> open = const [];
    List<NDLScoredResult> preview = const [];
    NDLRankedSearch? primary;
    var finished = false;
    JapaneseMatches? latest;
    JapaneseMatches merged() => JapaneseMatches.merge(
          query,
          ndl: primary,
          preview: preview,
          japan: japan,
          open: open,
          fullName: fullName,
        );
    JapaneseMatches found() {
      final matches = merged();
      if (matches.items.isNotEmpty) return matches;
      // rather the series than nothing when only the volume is missing
      final series = quick.seriesOf(query, mode);
      return series.isEmpty
          ? matches
          : JapaneseMatches.merge(SearchQuery.parse(query.core),
              ndl: primary,
              japan: series,
              fullName: fullName,
              missingVolume: true);
    }

    JapaneseMatches snapshot() => latest ??= found();

    void update() {
      latest = null;
      if (!finished && !token.cancelled) onPreview(snapshot());
    }

    var loadingOthers = false;
    Future<void> loadPrimary() async {
      try {
        primary = await ndl.searchBooks(
          query: text,
          mode: mode,
          token: token,
          onStatus: onStatus,
          onPreview: (items) {
            preview = items.take(6).toList();
            update();
          },
        );
      } on Exception {
        // Keep usable candidates if a later NDL request fails.
        primary = null;
      } finally {
        latest = null;
        if (loadingOthers && primary?.items.isNotEmpty == true) update();
      }
    }

    final main = loadPrimary();
    // Cached answers finish in microtasks. Start the other catalogs on
    // the next event, without adding a fixed delay to every new title.
    await Future<void>.delayed(Duration.zero);
    if (token.cancelled) return null;
    final immediate = primary;
    if (immediate != null) {
      final cached = _combined[immediate];
      if (cached != null) return cached;
      if (immediate.items.isNotEmpty) return snapshot();
    }

    // Keep matching editions visible even if a more specific query
    // returns only a special edition or is rate limited.
    if (japan.isNotEmpty) update();

    // Both secondary lookups run concurrently with any remaining NDL work.
    Future<void> load(bool fromJapan) async {
      final books =
          await quick.search(text, mode, japanSearch: fromJapan, token: token);
      if (finished || token.cancelled || books.isEmpty) return;
      if (fromJapan) {
        // A cached prefix can contain the exact volume already shown.
        if (books.every(japan.contains)) return;
        japan = [...books, ...japan];
      } else {
        open = books;
      }
      update();
    }

    // Nothing by the words typed, or not the volume: the first word may be
    // what people call it. このすば 2 is no volume of another このすば….
    Future<void> tryFullName() async {
      final names = this.names;
      bool found() {
        latest = null;
        final now = snapshot();
        return now.items.isNotEmpty && !now.missingVolume;
      }

      if (names == null ||
          query.tokens.isEmpty ||
          (mode != NDLSearchMode.general && mode != NDLSearchMode.title) ||
          found()) {
        return;
      }
      final short = query.tokens.first;
      final name = await names.of(short, token);
      if (name == null || finished || token.cancelled) return;
      final full = name + query.normalized.substring(short.length);
      final books = await quick.search(full, mode,
          japanSearch: true, token: token, wait: true);
      // answers to the words as typed come first
      if (finished || token.cancelled || found()) return;
      final typed = query;
      final series = snapshot().items.isNotEmpty;
      query = SearchQuery.parse(full);
      fullName = name;
      japan = books;
      latest = null;
      final now = snapshot();
      if (now.items.isEmpty || (series && now.missingVolume)) {
        query = typed;
        fullName = null;
        japan = const [];
        latest = null;
      } else {
        update();
      }
    }

    Future<void> loadJapan() async {
      await load(true);
      if (finished || token.cancelled) return;
      await tryFullName();
      // only now, so that it isn't replaced under the finger
      if (snapshot().missingVolume) update();
    }

    loadingOthers = true;
    await Future.any<void>([
      Future.wait([main, loadJapan(), load(false)]).then<void>((_) {}),
      token.whenCancelled,
    ]);
    finished = true;
    if (token.cancelled) return null;
    final result = snapshot();
    final answer = primary;
    if (answer == null && result.items.isEmpty) return null;
    if (answer != null && (japan.isNotEmpty || open.isNotEmpty)) {
      _combined[answer] = result;
    }
    return result;
  }
}
