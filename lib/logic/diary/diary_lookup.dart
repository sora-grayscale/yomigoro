import 'package:flutter/foundation.dart';
import 'package:openreads/resources/wikidata_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether titles typed in the diary are looked up on Wikidata, and the
/// search that does it. On unless turned off; only the title is sent.
class DiaryLookup {
  DiaryLookup._();

  static const _key = 'diary_wikidata_lookup';
  // told again since titles go to Wikipedia too
  static const _noticedKey = 'diary_wikidata_noticed_2';

  /// Whether a title was sent before, after the line under the title field
  /// told what is sent. False till read from the settings.
  static bool isNoticed = false;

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
      isNoticed = prefs.getBool(_noticedKey) ?? false;
    } catch (_) {
      // a setting that can't be read may be off
      on = false;
    }
    // turned on or off meanwhile
    return enabled.value ??= on;
  }

  /// Turns lookups on or off, at once; throws when that can't be kept
  /// for the next time the app starts
  static Future<void> setEnabled(bool on) async {
    enabled.value = on;
    if (!on) search.cancel();
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_key, on)) {
      throw StateError('The setting was not saved');
    }
  }

  /// A title is being sent, after the line told what is sent
  static Future<void> noticed() async {
    if (isNoticed) return;
    isNoticed = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_noticedKey, true);
    } catch (_) {
      // told again next time
    }
  }
}
