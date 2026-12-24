import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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

  /// Returns what the file is deleted by. Throws when not all is there.
  Future<String> write(String folder, String name, Uint8List bytes) async {
    final file = await SafStream()
        // not as a zip, which would have its ending added to the name
        .writeFileBytes(folder, name, 'application/octet-stream', bytes);
    final uri = file.uri.toString();
    final written = await SafUtil().stat(uri, false);
    if (written == null || written.length != bytes.length) {
      throw StateError('The backup is not complete');
    }
    return uri;
  }

  Future<void> delete(String file) => SafUtil().delete(file, false);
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
  final List<String> files;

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
    List<String>? files,
  }) =>
      AutoBackupState(
        folder: folder,
        folderName: folderName,
        last: last ?? this.last,
        lastByHand: lastByHand ?? this.lastByHand,
        failed: failed ?? this.failed,
        changed: changed ?? this.changed,
        files: files ?? this.files,
      );

  Map<String, Object?> toJson() => {
        'folder': folder,
        'name': folderName,
        'last': last?.toIso8601String(),
        'by_hand': lastByHand?.toIso8601String(),
        'failed': failed,
        'changed': changed,
        'files': files,
      };

  static AutoBackupState fromJson(Map<String, dynamic> json) => AutoBackupState(
        folder: json['folder'] as String?,
        folderName: json['name'] as String? ?? '',
        last: DateTime.tryParse(json['last'] as String? ?? ''),
        lastByHand: DateTime.tryParse(json['by_hand'] as String? ?? ''),
        failed: json['failed'] == true,
        changed: json['changed'] != false,
        files: (json['files'] as List? ?? const []).cast<String>(),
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
    final before = state.value;
    await _save(AutoBackupState(
      folder: folder.key,
      folderName: folder.value,
      lastByHand: before.lastByHand,
      files: before.folder == folder.key ? before.files : const [],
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
  static Future<void> run(Future<Uint8List?> Function() read,
      {DateTime? now}) async {
    if (_running) return;
    _running = true;
    try {
      await load();
      final time = now ?? DateTime.now();
      final folder = state.value.folder;
      if (folder == null || !isDue(state.value, time)) return;
      final changes = _changes;
      try {
        final bytes = await read();
        // an empty shelf must not take the place of a full one
        if (bytes == null) return;
        final file = await place.write(folder, _nameAt(time), bytes);
        // turned off, or another folder chosen meanwhile
        if (state.value.folder != folder) return;
        final files = [...state.value.files, file];
        while (files.length > kept) {
          final old = files.removeAt(0);
          try {
            await place.delete(old);
          } catch (_) {
            // deleted or moved by the user
          }
        }
        if (state.value.folder != folder) return;
        await _save(state.value.copyWith(
          last: time,
          failed: false,
          changed: changes != _changes,
          files: files,
        ));
      } catch (_) {
        if (state.value.folder != folder) return;
        await _save(state.value.copyWith(failed: true));
      }
    } finally {
      _running = false;
    }
  }

  static String _nameAt(DateTime time) {
    String two(int n) => '$n'.padLeft(2, '0');
    return 'Yomigoro-${time.year}-${two(time.month)}-${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}.backup';
  }
}
