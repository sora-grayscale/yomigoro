import 'dart:async';

import 'package:openreads/core/helpers/ndl_ranking.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/japanese_quick_search.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// One snapshot of the first page. NDL retains its own pagination cursor.
class JapaneseMatches {
  JapaneseMatches._(this.ndl, this.items, this.sources);
  final NDLRankedSearch? ndl;
  final List<NDLScoredResult> items;
  // Only editions absent from NDL need the alternative source UI.
  final Map<String, String> sources;

  static JapaneseMatches merge(
    SearchQuery query, {
    NDLRankedSearch? ndl,
    List<NDLScoredResult> preview = const [],
    List<NDLSearchResult> japan = const [],
    List<NDLSearchResult> open = const [],
  }) {
    final primary = ndl?.items ?? preview;
    if (japan.isEmpty && open.isEmpty) {
      return JapaneseMatches._(ndl, primary, const {});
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
    return JapaneseMatches._(ndl, ranked, sources);
  }
}

class JapaneseBookSearch {
  JapaneseBookSearch(this.ndl, this.quick);
  final NDLSearchService ndl;
  final JapaneseQuickSearch quick;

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
    final query = SearchQuery.parse(text);
    var japan = quick.cachedVolume(query, mode);
    List<NDLSearchResult> open = const [];
    List<NDLScoredResult> preview = const [];
    NDLRankedSearch? primary;
    var finished = false;
    JapaneseMatches? latest;
    JapaneseMatches snapshot() => latest ??= JapaneseMatches.merge(
          query,
          ndl: primary,
          preview: preview,
          japan: japan,
          open: open,
        );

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

    loadingOthers = true;
    await Future.any<void>([
      Future.wait([main, load(true), load(false)]).then<void>((_) {}),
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
