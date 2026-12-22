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
      {this.fullName, this.fullText, this.missingVolume = false});
  final NDLRankedSearch? ndl;
  final List<NDLScoredResult> items;
  // Only editions absent from NDL need the alternative source UI.
  final Map<String, String> sources;

  /// The title searched for instead of the short name typed
  final String? fullName;

  /// The words typed with [fullName] in them, to search for those
  final String? fullText;

  /// The volume asked for wasn't found: these are others, or of a title
  /// like it
  final bool missingVolume;

  static JapaneseMatches merge(
    SearchQuery query, {
    NDLRankedSearch? ndl,
    List<NDLScoredResult> preview = const [],
    List<NDLSearchResult> japan = const [],
    List<NDLSearchResult> open = const [],
    bool missingVolume = false,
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
    return JapaneseMatches._(ndl, ranked, sources,
        missingVolume: missingVolume);
  }
}

/// Whether [items] are all of other volumes than [query] asks for. One that
/// doesn't tell its volume may be it.
bool _otherVolumes(List<NDLScoredResult> items, SearchQuery query) =>
    query.hasVolume &&
    items.isNotEmpty &&
    items.every((s) => s.score <= s.base - 25);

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
    final query = SearchQuery.parse(text);
    // the title of a short name typed, and what was found by it
    String? fullName;
    SearchQuery? fullQuery;
    String? fullText;
    List<NDLSearchResult> byFullName = const [];
    var fullMissing = false;
    var triedFullName = false;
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
        );
    JapaneseMatches byWords() {
      final matches = merged();
      if (_otherVolumes(matches.items, query)) {
        return JapaneseMatches._(matches.ndl, matches.items, matches.sources,
            missingVolume: true);
      }
      if (matches.items.isNotEmpty) return matches;
      // rather the series than nothing when only the volume is missing
      final series = quick.seriesOf(query, mode);
      return series.isEmpty
          ? matches
          : JapaneseMatches.merge(SearchQuery.parse(query.core),
              ndl: primary, japan: series, missingVolume: true);
    }

    JapaneseMatches found() {
      final typed = byWords();
      final full = fullQuery;
      if (full == null ||
          (!typed.missingVolume && hasStrongMatch(typed.items, query))) {
        return typed;
      }
      final named = JapaneseMatches.merge(full, japan: byFullName);
      final keys = {
        for (final s in named.items) NDLSearchService.resultKey(s.result)
      };
      // each ranked by its own words, those of the full title first
      return JapaneseMatches._(
          primary,
          [
            ...named.items,
            if (!typed.missingVolume)
              for (final s in typed.items)
                if (keys.add(NDLSearchService.resultKey(s.result))) s
          ],
          {...typed.sources, ...named.sources},
          fullName: fullName,
          fullText: fullText,
          missingVolume: fullMissing);
    }

    JapaneseMatches snapshot() => latest ??= found();

    void update() {
      latest = null;
      if (finished || token.cancelled) return;
      // other volumes only once the full title was tried, so that they
      // aren't replaced under the finger
      if (snapshot().missingVolume && !triedFullName) return;
      onPreview(snapshot());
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
          // a word is sent on only when it is known to find nothing
          !quick.hasAnswer(query) ||
          found()) {
        return;
      }
      final short = query.tokens.first;
      final name = await names.of(short, token);
      if (name == null || finished || token.cancelled) return;
      final full = name + query.normalized.substring(short.length);
      final fullWords = SearchQuery.parse(full);
      var books = await quick.search(full, mode,
          japanSearch: true, token: token, wait: true);
      final missing = books.isEmpty;
      if (missing && snapshot().items.isEmpty) {
        books = quick.seriesOf(fullWords, mode);
      }
      // answers to the words as typed come first
      if (books.isEmpty || finished || token.cancelled || found()) return;
      fullName = name;
      fullText = full;
      fullQuery = missing ? SearchQuery.parse(fullWords.core) : fullWords;
      fullMissing = missing;
      byFullName = books;
      update();
    }

    Future<void> loadJapan() async {
      await load(true);
      if (finished || token.cancelled) return;
      await tryFullName();
      if (finished || token.cancelled) return;
      triedFullName = true;
      latest = null;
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
