import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/resources/cover_finder.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The source of a cover the user gave, with a file of works to add
/// (docs/media-diary.md): it is theirs, kept for good, and never looked up
const coverOwn = 'own';

/// A cover kept on this phone
class DiaryCover {
  const DiaryCover(this.file, this.source, this.page, this.found);

  final File file;
  // coverTmdb, coverCommons or coverTvmaze, and its page there; coverOwn
  // with no page
  final String source;
  final String page;
  final DateTime found;
}

/// The covers of the works of the diary. Those found are in the cache of
/// the app only: not in the diary nor its backup, and found again when they
/// are gone. TMDb lets nothing of it be kept over six months, so its covers
/// are asked for again after five and deleted by six. Those the user gave
/// ([setOwn]) are in the documents of the app, in the backup, and shown
/// before anything is looked for.
///
/// Nothing is asked until the user says covers are to be shown, as the IDs
/// of the works seen go to other sites. Then only for works on screen, a
/// few at a time.
class DiaryCovers {
  DiaryCovers._();

  static const _key = 'diary_covers';
  static const _friendsKey = 'diary_covers_friends';
  static const _tmdbKeyKey = 'tmdb_key';
  static const _secrets = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  /// The key releases are built with, if any
  static const _builtInKey = String.fromEnvironment('TMDB_KEY');

  static const _again = Duration(days: 150);
  static const _longest = Duration(days: 180);
  static const _noneFor = Duration(days: 14);
  static const _atOnce = 3;

  /// Whether covers are shown: null until the user says. See [loaded].
  static final enabled = ValueNotifier<bool?>(null);

  /// Whether covers of friends' works are looked for too, which tells the
  /// sites asked of what they watched: null until the user says
  static final friends = ValueNotifier<bool?>(null);

  /// Whether [enabled] was read from the settings
  static final loaded = ValueNotifier<bool>(false);

  /// The user's own key for TMDb, '' if none
  static final ownKey = ValueNotifier<String>('');

  /// Goes up when covers may be found that weren't before
  static final round = ValueNotifier<int>(0);

  /// Replaced in tests
  static CoverFinder finder = CoverFinder();
  static DateTime Function() clock = DateTime.now;
  static Directory? _directory;
  static Directory? _ownDirectory;
  @visibleForTesting
  static set directory(Directory? directory) {
    _directory = directory;
    _known.clear();
    _finding.clear();
    _failed.clear();
    _overviewFailed.clear();
  }

  /// Where the user's own covers are kept: set by main to the documents
  /// of the app, by tests to a folder of theirs
  static set ownDirectory(Directory? directory) {
    _ownDirectory = directory;
    _own.clear();
  }

  // the user's own covers by work ID, null for none
  static final _own = <String, DiaryCover?>{};

  static String get _tmdbKey =>
      ownKey.value.isNotEmpty ? ownKey.value : _builtInKey;

  // covers read from the cache by item, null for none
  static final _known = <String, DiaryCover?>{};
  static final _finding = <String, Future<DiaryCover?>>{};
  // when finding one failed, to try again after a while
  static final _failed = <String, DateTime>{};

  // goes up when what is being found out no longer holds
  static int _generation = 0;

  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value ??= prefs.getBool(_key);
      friends.value ??= prefs.getBool(_friendsKey);
    } catch (_) {
      // a setting that can't be read may be off
      enabled.value ??= false;
    }
    try {
      ownKey.value = await _secrets.read(key: _tmdbKeyKey) ?? '';
    } catch (_) {
      // without it, as if there were none
    }
    loaded.value = true;
    unawaited(_sweep());
    unawaited(sweepOwn());
  }

  /// Shows covers or not, at once; throws when that can't be kept for the
  /// next time the app starts
  static Future<void> setEnabled(bool on) async {
    enabled.value = on;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_key, on)) {
      throw StateError('The setting was not saved');
    }
  }

  static Future<void> setFriends(bool on) async {
    friends.value = on;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_friendsKey, on)) {
      throw StateError('The setting was not saved');
    }
  }

  /// Keeps the user's key for TMDb, and looks again for covers there
  static Future<void> setOwnKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await _secrets.delete(key: _tmdbKeyKey);
    } else {
      await _secrets.write(key: _tmdbKeyKey, value: trimmed);
    }
    ownKey.value = trimmed;
    await _forgetNone();
    // answers under way were found without it
    _generation++;
    _finding.clear();
    _known.clear();
    _failed.clear();
    _overviewFailed.clear();
    round.value++;
  }

  /// In a row whose item only a friend's card tells: looked for while
  /// [friends] allows it
  static const ofFriend = 'of_friend';

  static bool _allowed(DiaryRow work) =>
      enabled.value == true &&
      (work[ofFriend] != true || friends.value == true);

  static String? _item(DiaryRow work) {
    final ids = work['external_ids'];
    final item = ids is Map ? ids['wikidata'] : null;
    return item is String && _itemId.hasMatch(item) ? item : null;
  }

  static final _itemId = RegExp(r'^Q\d+$');

  /// The cover of [work] if it was read already, to show at once
  static DiaryCover? known(DiaryRow work) {
    final own = _own[work['id']];
    if (own != null) return own;
    return _allowed(work) ? _known[_item(work)] : null;
  }

  /// The cover of [work], the user's own, from the cache or found now; null
  /// when there is none, covers are off, or it couldn't be found out now
  static Future<DiaryCover?> of(DiaryRow work) async {
    final own = await _ownOf(work['id']);
    if (own != null) return own;
    if (!_allowed(work)) return null;
    final item = _item(work);
    if (item == null) return null;
    if (_known.containsKey(item)) {
      final cover = _known[item];
      // the phone may have emptied the cache
      if (cover == null || await cover.file.exists()) return cover;
      _known.remove(item);
    }
    final failed = _failed[item];
    if (failed != null &&
        clock().difference(failed) < const Duration(minutes: 1)) {
      return null;
    }
    final finding = _finding[item];
    if (finding != null) return finding;
    final found = _find(item, work);
    _finding[item] = found;
    try {
      return await found;
    } finally {
      // the answer is known, or failed, by now
      if (identical(_finding[item], found)) _finding.remove(item);
    }
  }

  static Future<DiaryCover?> _find(String item, DiaryRow work) async {
    DiaryCover? kept;
    final generation = _generation;
    try {
      final directory = await _folder();
      final meta = File(path.join(directory.path, '$item.json'));
      final image = File(path.join(directory.path, '$item.img'));
      final key = _tmdbKey;
      final now = clock();
      final read = await _read(meta);
      if (read != null) {
        final age = now.difference(read.found);
        final source = read.source;
        if (source == _none) {
          // with a key there is more to ask
          if (age < _noneFor && (read.page == _keyed || key.isEmpty)) {
            return _known[item] = null;
          }
        } else if (source == coverTmdb && age >= _longest) {
          await _delete(image, meta);
        } else if (await image.exists()) {
          kept = DiaryCover(image, source, read.page, read.found);
          final better = source != coverTmdb && key.isNotEmpty
              ? age >= _noneFor
              : source == coverTmdb && age >= _again;
          if (!better) return _known[item] = kept;
        }
      }

      final ids = work['external_ids'] as Map;
      bool stale() => !_allowed(work) || generation != _generation;
      final found = await _inTurn(() async {
        // turned off, or a key given, while waiting for its turn
        if (stale()) return null;
        return finder.find(item, diaryKind(work), ids, tmdbKey: key);
      });
      if (stale()) return null;
      if (found == null) {
        if (kept != null) return _known[item] = kept;
        await _write(meta, _none, key.isEmpty ? '' : _keyed, now);
        return _known[item] = null;
      }
      // over the old image at once, so a half written one is never shown
      final part = File('${image.path}.part');
      await part.writeAsBytes(found.image, flush: true);
      await part.rename(image.path);
      await _write(meta, found.source, found.page, now);
      return _known[item] = DiaryCover(image, found.source, found.page, now);
    } catch (_) {
      if (generation == _generation) _failed[item] = clock();
      return kept;
    }
  }

  // overviews that couldn't be found out, to try again after a while
  static final _overviewFailed = <String, DateTime>{};

  /// What [work] is about, from TMDb, kept beside its cover and as long:
  /// asked again after five months, gone by six. Null when there is none,
  /// covers are off, or it couldn't be found out now. As with covers,
  /// nothing is asked for a work with a cover of the user's own.
  static Future<FoundOverview?> overviewOf(DiaryRow work) async {
    final item = _item(work);
    if (item == null || !_allowed(work)) return null;
    final paths =
        CoverFinder.tmdbPaths(diaryKind(work), work['external_ids'] as Map);
    if (paths.isEmpty) return null;
    // of these numbers: they can be given later, or the kind changed
    final name = '$item.${paths.join('.').replaceAll('/', '-')}';
    final generation = _generation;
    bool stale() => !_allowed(work) || generation != _generation;
    FoundOverview? kept;
    try {
      // swept with the covers, by its source and when it was found
      final file = File(path.join((await _folder()).path, '$name.about.json'));
      final read = await _read(file);
      final now = clock();
      if (read != null) {
        final age = now.difference(read.found);
        if (read.source == _none) {
          if (age < _noneFor) return null;
        } else if (age < _longest) {
          final text = (jsonDecode(await file.readAsString()) as Map)['text'];
          if (text is String) kept = FoundOverview(text, read.page);
          if (kept != null && age < _again) return stale() ? null : kept;
        }
      }
      final key = _tmdbKey;
      final own = await _ownOf(work['id']);
      if (stale()) return null;
      if (key.isEmpty || own != null) return kept;
      final failed = _overviewFailed[name];
      if (failed != null &&
          now.difference(failed) < const Duration(minutes: 1)) {
        return kept;
      }
      final found = await finder.overview(paths, tmdbKey: key);
      // turned off, or another key given, meanwhile
      if (stale()) return null;
      await file.writeAsString(jsonEncode({
        'source': found == null ? _none : coverTmdb,
        'page': found?.page ?? _keyed,
        'found': now.toUtc().toIso8601String(),
        if (found != null) 'text': found.text,
      }));
      return found;
    } catch (_) {
      if (stale()) return null;
      _overviewFailed[name] = clock();
      return kept;
    }
  }

  static const _none = 'none', _keyed = 'keyed';

  static Future<DiaryCover?> _ownOf(Object? id) async {
    if (id is! String) return null;
    if (_own.containsKey(id)) {
      final cover = _own[id];
      if (cover == null || await cover.file.exists()) return cover;
    }
    try {
      final file = _ownFile(await _ownFolder(), id);
      if (!await file.exists()) return _own[id] = null;
      return _own[id] =
          DiaryCover(file, coverOwn, '', await file.lastModified());
    } catch (_) {
      return null;
    }
  }

  /// Keeps [image] as the user's own cover of the work, over any other
  static Future<void> setOwn(String workId, List<int> image) async {
    final file = _ownFile(await _ownFolder(), workId);
    // over the old image at once, so a half written one is never shown
    final part = File('${file.path}.part');
    await part.writeAsBytes(image, flush: true);
    await part.rename(file.path);
    _own[workId] = DiaryCover(file, coverOwn, '', clock());
    round.value++;
  }

  /// Takes the user's own cover off a work that stays
  static Future<void> removeOwn(String workId) async {
    final file = _ownFile(await _ownFolder(), workId);
    if (await file.exists()) await file.delete();
    _own.remove(workId);
    round.value++;
  }

  /// The user's own cover of a work, null for none
  static Future<DiaryCover?> ownOf(String workId) => _ownOf(workId);

  /// Puts the own cover of a deleted work aside, for [restoreOwn]; it is
  /// deleted when the app starts again
  static Future<void> deleteOwn(String workId) async {
    try {
      final file = _ownFile(await _ownFolder(), workId);
      if (await file.exists()) await file.rename('${file.path}$_gone');
    } catch (_) {
      // a cover of no work, swept later
    }
    _own.remove(workId);
    round.value++;
  }

  /// Brings back the cover [deleteOwn] put aside
  static Future<void> restoreOwn(String workId) async {
    try {
      final file = _ownFile(await _ownFolder(), workId);
      final gone = File('${file.path}$_gone');
      if (await gone.exists()) await gone.rename(file.path);
    } catch (_) {
      // then the work has no cover
    }
    _own.remove(workId);
    round.value++;
  }

  /// The own covers there are, by work ID, as they go into a backup
  static Future<Map<String, File>> ownFiles() async {
    final files = <String, File>{};
    try {
      await for (final file in (await _ownFolder()).list()) {
        if (file is File && file.path.endsWith(_ownExtension)) {
          files[path.basenameWithoutExtension(file.path)] = file;
        }
      }
    } catch (_) {
      // none then
    }
    return files;
  }

  /// The own covers replaced by those of a restored backup, by work ID
  static Future<void> replaceOwn(Map<String, List<int>> images) async =>
      (await stageOwn(images))();

  /// Writes [images] beside the own covers there are. What is returned puts
  /// them in their place.
  static Future<Future<void> Function()> stageOwn(
      Map<String, List<int>> images) async {
    final folder = await _ownFolder();
    final staged = Directory('${folder.path}_restored');
    if (await staged.exists()) await staged.delete(recursive: true);
    await staged.create(recursive: true);
    try {
      for (final entry in images.entries) {
        await _ownFile(staged, entry.key)
            .writeAsBytes(entry.value, flush: true);
      }
    } catch (_) {
      await staged.delete(recursive: true);
      rethrow;
    }
    return () async {
      await for (final file in folder.list()) {
        if (file is File) await file.delete();
      }
      _own.clear();
      for (final id in images.keys) {
        await _ownFile(staged, id).rename(_ownFile(folder, id).path);
      }
      await staged.delete(recursive: true);
      round.value++;
    };
  }

  static const _ownExtension = '.jpg', _gone = '.gone';

  static File _ownFile(Directory folder, String workId) =>
      File(path.join(folder.path, '$workId$_ownExtension'));

  static Future<Directory> _ownFolder() async {
    final directory = _ownDirectory ??= Directory(path.join(
        (await getApplicationDocumentsDirectory()).path, 'diary_covers'));
    return directory.create(recursive: true);
  }

  /// Deletes the own covers of works deleted before the last start
  @visibleForTesting
  static Future<void> sweepOwn() async {
    try {
      await for (final file in (await _ownFolder()).list()) {
        if (file is File && file.path.endsWith(_gone)) await file.delete();
      }
    } catch (_) {
      // next time
    }
  }

  static Future<Directory> _folder() async {
    final directory = _directory ??= Directory(
        path.join((await getApplicationCacheDirectory()).path, 'diary_covers'));
    return directory.create(recursive: true);
  }

  static Future<DiaryCover?> _read(File meta) async {
    try {
      final data = jsonDecode(await meta.readAsString()) as Map;
      return DiaryCover(meta, data['source'] as String, data['page'] as String,
          DateTime.parse(data['found'] as String));
    } catch (_) {
      // not there, or not whole
      return null;
    }
  }

  static Future<void> _write(
          File meta, String source, String page, DateTime found) =>
      meta.writeAsString(jsonEncode({
        'source': source,
        'page': page,
        'found': found.toUtc().toIso8601String(),
      }));

  static Future<void> _delete(File image, File meta) async {
    for (final file in [image, meta]) {
      if (await file.exists()) await file.delete();
    }
  }

  /// Forgets where none was found, as a new key may find more
  static Future<void> _forgetNone() async {
    try {
      await for (final file in (await _folder()).list()) {
        if (file is! File || !file.path.endsWith('.json')) continue;
        if ((await _read(file))?.source == _none) await file.delete();
      }
    } catch (_) {
      // they are asked for again in two weeks
    }
  }

  /// Deletes covers of TMDb kept for six months, of works not looked at
  /// since
  static Future<void> _sweep() async {
    try {
      final directory = await _folder();
      await for (final file in directory.list()) {
        if (file is! File || !file.path.endsWith('.json')) continue;
        final read = await _read(file);
        if (read == null ||
            read.source == coverTmdb &&
                clock().difference(read.found) >= _longest) {
          final base = path.withoutExtension(file.path);
          await _delete(File('$base.img'), file);
        }
      }
    } catch (_) {
      // next time
    }
  }

  static int _running = 0;
  static final _waiting = <Completer<void>>[];

  /// At most [_atOnce] at a time, the latest asked first: what is on
  /// screen now rather than what was scrolled past
  static Future<T> _inTurn<T>(Future<T> Function() run) async {
    if (_running >= _atOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      return await run();
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeLast().complete();
      }
    }
  }
}
