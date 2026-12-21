import 'package:flutter/foundation.dart';
import 'package:openreads/resources/wikidata_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether titles typed in the diary are looked up on Wikidata, and the
/// search that does it. On unless turned off; only the title is sent.
class DiaryLookup {
  DiaryLookup._();

  static const _key = 'diary_wikidata_lookup';

  /// Replaced in tests
  static WikidataSearch search = WikidataSearch();

  /// Null until read from the settings
  static final enabled = ValueNotifier<bool?>(null);

  static Future<bool> load() async {
    final known = enabled.value;
    if (known != null) return known;
    bool on;
    try {
      final prefs = await SharedPreferences.getInstance();
      on = prefs.getBool(_key) ?? true;
    } catch (_) {
      // a setting that can't be read may be off
      on = false;
    }
    // turned on or off meanwhile
    return enabled.value ??= on;
  }

  static Future<void> setEnabled(bool on) async {
    enabled.value = on;
    if (!on) search.cancel();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, on);
  }
}
