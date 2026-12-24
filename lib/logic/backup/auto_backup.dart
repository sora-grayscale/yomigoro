import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where backups are kept outside of the app, so that they are there when
/// the app isn't
class BackupFolder {
  const BackupFolder();

  /// Asks for a folder that can be written to from now on
  Future<MapEntry<String, String>?> pick() async {
    final folder = await SafUtil()
        .pickDirectory(writePermission: true, persistablePermission: true);
    return folder == null ? null : MapEntry(folder.uri, folder.name);
  }

  /// Writes a file. Throws when not all of it is there.
  Future<BackupFile> write(String folder, String name, Uint8List bytes) async {
    final temporary = File('${(await getTemporaryDirectory()).path}/$name');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      // not as a zip, which would have its ending added to the name
      final file = await SafStream().pasteLocalFile(
          temporary.path, folder, name, 'application/octet-stream');
      final uri = file.uri.toString();
      final written = await SafUtil().stat(uri, false);
      if (written == null || written.length != bytes.length) {
        throw StateError('The backup is not complete');
      }
      return BackupFile(uri, bytes.length);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  /// Deletes [file], unless there is another of its name by now
  Future<void> delete(BackupFile file) async {
    final there = await SafUtil().stat(file.uri, false);
    if (there == null || there.length != file.length) return;
    await SafUtil().delete(file.uri, false);
  }
}

@immutable
class BackupFile {
  const BackupFile(this.uri, this.length);

  final String uri;
  final int length;
}

/// A backup to be written
class EncodedBackup {
  const EncodedBackup(this.bytes, this.content);

  final Uint8List bytes;

  /// The same for two backups of the same records
  final String content;
}

@immutable
class AutoBackupState {
  const AutoBackupState({
    this.folder,
    this.folderName = '',
    this.last,
    this.lastByHand,
    this.failed = false,
    this.changed = true,
    this.files = const [],
    this.content,
  });

  /// Null while there are no backups by themselves
  final String? folder;
  final String folderName;

  /// When one was made by itself, and one by the user
  final DateTime? last;
  final DateTime? lastByHand;

  /// The last one couldn't be saved, e.g. as the folder is gone
  final bool failed;

  /// Something was recorded since [last]
  final bool changed;

  /// What was written to [folder] by itself, the oldest first. Nothing else
  /// in it is ever deleted, e.g. the backups of a phone before this one.
  final List<BackupFile> files;

  /// What the newest of them is of, see [EncodedBackup.content]
  final String? content;

  bool get on => folder != null;

  DateTime? get newest {
    final a = last, b = lastByHand;
    if (a == null || b == null) return a ?? b;
    return a.isAfter(b) ? a : b;
  }

  AutoBackupState copyWith({
    DateTime? last,
    DateTime? lastByHand,
    bool? failed,
    bool? changed,
    List<BackupFile>? files,
    String? content,
  }) =>
      AutoBackupState(
        folder: folder,
        folderName: folderName,
        last: last ?? this.last,
        lastByHand: lastByHand ?? this.lastByHand,
        failed: failed ?? this.failed,
        changed: changed ?? this.changed,
        files: files ?? this.files,
        content: content ?? this.content,
      );

  Map<String, Object?> toJson() => {
        'folder': folder,
        'name': folderName,
        'last': last?.toIso8601String(),
        'by_hand': lastByHand?.toIso8601String(),
        'failed': failed,
        'changed': changed,
        'files': [
          for (final file in files) {'uri': file.uri, 'length': file.length},
        ],
        'content': content,
      };

  static AutoBackupState fromJson(Map<String, dynamic> json) => AutoBackupState(
        folder: json['folder'] as String?,
        folderName: json['name'] as String? ?? '',
        last: DateTime.tryParse(json['last'] as String? ?? ''),
        lastByHand: DateTime.tryParse(json['by_hand'] as String? ?? ''),
        failed: json['failed'] == true,
        changed: json['changed'] != false,
        files: [
          for (final file in json['files'] as List? ?? const [])
            BackupFile(file['uri'] as String, file['length'] as int),
        ],
        content: json['content'] as String?,
      );
}

/// Keeps a backup in a folder of the user's: one a day, of the days
/// something was recorded, the newest [kept] of them
class AutoBackup {
  AutoBackup._();

  static const kept = 7;
  static const _key = 'auto_backup';

  static final state = ValueNotifier(const AutoBackupState());

  @visibleForTesting
  static BackupFolder place = const BackupFolder();

  static Future<void>? _loading;
  static bool _running = false;

  /// How often what was recorded changed, to know of a change meanwhile
  static int _changes = 0;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final json = (await SharedPreferences.getInstance()).getString(_key);
    if (json == null) return;
    try {
      state.value =
          AutoBackupState.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (_) {
      // off, as at first
    }
  }

  @visibleForTesting
  static void reset() {
    _loading = null;
    _running = false;
    state.value = const AutoBackupState();
  }

  static Future<void> _save(AutoBackupState value) async {
    state.value = value;
    await (await SharedPreferences.getInstance())
        .setString(_key, jsonEncode(value.toJson()));
  }

  /// Asks for the folder, false when none was chosen
  static Future<bool> choose() async {
    await load();
    final folder = await place.pick();
    if (folder == null) return false;
    // the same one again, e.g. as it couldn't be written to
    if (state.value.folder == folder.key) return true;
    await _save(AutoBackupState(
      folder: folder.key,
      folderName: folder.value,
      lastByHand: state.value.newest,
    ));
    return true;
  }

  /// No more of them, those there are stay
  static Future<void> turnOff() async {
    await load();
    await _save(AutoBackupState(lastByHand: state.value.newest));
  }

  static Future<void> madeByHand(DateTime now) async {
    await load();
    await _save(state.value.copyWith(lastByHand: now));
  }

  static Future<void> changed() async {
    _changes++;
    await load();
    if (!state.value.changed) await _save(state.value.copyWith(changed: true));
  }

  static bool isDue(AutoBackupState state, DateTime now) {
    if (!state.on || !state.changed) return false;
    final last = state.last;
    return state.failed ||
        last == null ||
        last.year != now.year ||
        last.month != now.month ||
        last.day != now.day;
  }

  /// Makes one of what [read] gives when it is due, which is null when
  /// there is nothing to back up. Never throws, a failure is told in [state].
  static Future<void> run(Future<EncodedBackup?> Function() read,
      {DateTime? now}) async {
    if (_running) return;
    _running = true;
    try {
      await load();
      final time = now ?? DateTime.now();
      String? folder;
      // once more when another folder was chosen meanwhile
      while (folder != state.value.folder && isDue(state.value, time)) {
        folder = state.value.folder;
        await _run(folder!, read, time);
      }
    } finally {
      _running = false;
    }
  }

  static Future<void> _run(String folder,
      Future<EncodedBackup?> Function() read, DateTime time) async {
    // turned off, or another folder chosen meanwhile
    bool left() => state.value.folder != folder;
    final changes = _changes;
    try {
      final backup = await read();
      // an empty shelf must not take the place of a full one
      if (backup == null || left()) return;
      if (backup.content == state.value.content && !state.value.failed) {
        // the same again would only push out older ones
        await _save(state.value.copyWith(changed: changes != _changes));
        return;
      }
      final file = await place.write(folder, _nameAt(time), backup.bytes);
      if (left()) return;
      await _save(state.value.copyWith(
        last: time,
        failed: false,
        changed: changes != _changes,
        files: [...state.value.files, file],
        content: backup.content,
      ));
    } catch (_) {
      if (!left()) await _save(state.value.copyWith(failed: true));
      return;
    }

    final files = state.value.files;
    final stay = files.sublist(max(0, files.length - kept));
    final again = <BackupFile>[];
    for (final old in files.take(files.length - stay.length)) {
      if (left()) return;
      try {
        await place.delete(old);
      } catch (_) {
        // the next time
        again.add(old);
      }
    }
    if (left() || files.length == stay.length) return;
    await _save(state.value.copyWith(files: [...again, ...stay]));
  }

  static String _nameAt(DateTime time) {
    String two(int n) => '$n'.padLeft(2, '0');
    return 'Yomigoro-${time.year}-${two(time.month)}-${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}.backup';
  }
}
