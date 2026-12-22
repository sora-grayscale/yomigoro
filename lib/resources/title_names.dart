import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// The title Japanese Wikipedia has for what people call a work: its
/// redirects know ハリポタ and このすば. Null when [answer] has none for
/// [word], or doesn't say which is meant: a page of several meanings, or a
/// part of an article on something else.
String? wikipediaTitle(Object? answer, String word) {
  final query = answer is Map ? answer['query'] : null;
  if (query is! Map) return null;
  List<Map> maps(Object? list) => [if (list is List) ...list.whereType<Map>()];
  final wanted = foldTitle(word);
  for (final redirect in maps(query['redirects'])) {
    final from = redirect['from'], to = redirect['to'];
    if (from is! String || to is! String || foldTitle(from) != wanted) continue;
    if (redirect['tofragment'] != null) continue;
    final several = maps(query['pages']).any((page) =>
        page['title'] == to &&
        page['pageprops'] is Map &&
        (page['pageprops'] as Map).containsKey('disambiguation'));
    if (several) continue;
    final title = to
        .replaceFirst(RegExp(r'\s*[(（][^()（）]*[)）]$'), '')
        .replaceFirst(RegExp(r'シリーズ$'), '')
        .trim();
    if (title.isNotEmpty && foldTitle(title) != wanted) return title;
  }
  return null;
}

/// Asks Japanese Wikipedia what a short name stands for. Only a word that
/// found no book is sent.
class TitleNames {
  TitleNames({Client? client, this.allowed}) : _client = client;

  /// Whether the user lets words go there
  final Future<bool> Function()? allowed;

  static const _longest = 40;

  final Client? _client;
  final _cache = <String, String?>{};

  Future<String?> of(String word, NDLSearchToken token) async {
    if (word.runes.length < 2 || word.runes.length > _longest) return null;
    if (allowed != null && !await allowed!()) return null;
    if (_cache.containsKey(word)) return _cache[word];
    if (token.cancelled) return null;
    final client = _client ?? Client();
    final abort = Completer<void>();
    void stop() {
      if (!abort.isCompleted) abort.complete();
    }

    unawaited(token.whenCancelled.then((_) => stop()));
    try {
      // はりぽた is known as ハリポタ
      final kana = foldTitle(word);
      final uri = Uri.https('ja.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'titles': {word, if (kana.isNotEmpty) kana}
            .map((w) => w.replaceAll('|', ' '))
            .join('|'),
        'redirects': '1',
        'prop': 'pageprops',
        'ppprop': 'disambiguation',
        'format': 'json',
        'formatversion': '2',
      });
      final request = AbortableRequest('GET', uri, abortTrigger: abort.future)
        ..headers['User-Agent'] =
            'Yomigoro (https://github.com/sora-grayscale/yomigoro)';
      final response = await client
          .send(request)
          .then(Response.fromStream)
          .timeout(const Duration(seconds: 3));
      if (token.cancelled || response.statusCode != 200) return null;
      if (_cache.length >= 50) _cache.remove(_cache.keys.first);
      return _cache[word] =
          wikipediaTitle(jsonDecode(utf8.decode(response.bodyBytes)), word);
    } catch (_) {
      // the search goes on without it
      return null;
    } finally {
      stop();
      if (_client == null) client.close();
    }
  }
}
