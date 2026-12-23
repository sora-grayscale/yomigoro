import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A heading with what is under it, in lines; '' for none
class ReleaseSection {
  ReleaseSection(this.heading);

  final String heading;
  final lines = <String>[];
}

/// What changed in a version, as written for its release
class ReleaseNote {
  ReleaseNote._(this.number, this.summary, this.sections);

  /// Reads docs/releases/v…-ja.[number].md: the sentence in bold, then the
  /// headings and points, up to how to install it
  factory ReleaseNote.parse(int number, String text) {
    final sections = [ReleaseSection('')];
    var summary = '';
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.startsWith('### ')) {
        final heading = plain(line.substring(4));
        if (heading.endsWith('へのインストール')) break;
        sections.add(ReleaseSection(heading));
      } else if (line.isEmpty || line.startsWith('#')) {
        continue;
      } else {
        final said = plain(line.startsWith('- ') ? line.substring(2) : line);
        if (summary.isEmpty) {
          summary = said;
        } else {
          sections.last.lines.add(said);
        }
      }
    }
    return ReleaseNote._(number, summary, [
      for (final section in sections)
        if (section.lines.isNotEmpty) section,
    ]);
  }

  final int number;
  final String summary;
  final List<ReleaseSection> sections;

  String get name => 'ja.$number';

  /// Without the marks of Markdown
  static String plain(String text) => text
      .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'\*\*|`'), '')
      .trim();
}

/// The notes of the releases, which are in the app, and which of them were
/// seen
class ReleaseNotes {
  static const _key = 'release_notes_seen';
  static final _file = RegExp(r'^docs/releases/v.*-ja\.(\d+)\.md$');

  /// Whether there is something new to tell
  static final unseen = ValueNotifier<bool>(false);

  @visibleForTesting
  static AssetBundle bundle = rootBundle;

  static Future<Map<int, String>> _files() async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final files = <int, String>{};
    for (final path in manifest.listAssets()) {
      final match = _file.firstMatch(path);
      if (match != null) files[int.parse(match[1]!)] = path;
    }
    return files;
  }

  static Future<int> _latest() async =>
      (await _files()).keys.fold<int>(0, (a, b) => a > b ? a : b);

  static Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final seen = preferences.getInt(_key) ?? 0;
      unseen.value = await _latest() > seen;
    } catch (_) {
      // it's only to tell what is new
    }
  }

  /// Nothing is new to who has just begun, or has seen it. Gives the number
  /// of the last seen before, null when none was.
  static Future<int?> markSeen() async {
    unseen.value = false;
    try {
      final preferences = await SharedPreferences.getInstance();
      final before = preferences.getInt(_key);
      await preferences.setInt(_key, await _latest());
      return before;
    } catch (_) {
      return null;
    }
  }

  /// All of them, the newest first
  static Future<List<ReleaseNote>> all() async {
    final files = await _files();
    final numbers = files.keys.toList()..sort((a, b) => b.compareTo(a));
    final notes = <ReleaseNote>[];
    for (final number in numbers) {
      try {
        // read once, so they aren't kept
        notes.add(ReleaseNote.parse(
            number, await bundle.loadString(files[number]!, cache: false)));
      } catch (_) {
        // the others are told without it
      }
    }
    return notes;
  }
}
