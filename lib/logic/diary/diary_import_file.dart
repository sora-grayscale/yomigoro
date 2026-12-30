import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_import.dart';
import 'package:openreads/logic/diary/diary_rules.dart';

/// A file of works to add, read: a .yomigoro-works.zip with works.json
/// and the covers it names, or works.json alone. See docs/media-diary.md.
class DiaryImportFile {
  const DiaryImportFile(this.rows, this.covers);

  /// The works of the file, checked ([parseDiaryImport])
  final List<DiaryRow> rows;

  /// The images of the archive by name
  final Map<String, Uint8List> covers;

  /// The name of the works in an archive
  static const worksName = 'works.json';

  /// Reads [bytes], an archive or JSON. Throws a [DiaryError] for a file
  /// that isn't one; for a cover named that isn't there, or isn't an
  /// image a cover may be ([validDiaryCover]), too.
  static DiaryImportFile read(Uint8List bytes) {
    String text;
    final covers = <String, Uint8List>{};
    if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes, verify: true);
      } catch (_) {
        throw const DiaryError(DiaryError.invalidJson);
      }
      String? works;
      for (final file in archive.files) {
        if (!file.isFile) continue;
        // with or without a folder around it
        final name = _plain(file.name);
        if (name == worksName) {
          works = utf8.decode(file.content as List<int>, allowMalformed: true);
        } else {
          covers[name] = Uint8List.fromList(file.content as List<int>);
        }
      }
      if (works == null) throw const DiaryError(DiaryError.invalidJson);
      text = works;
    } else {
      text = utf8.decode(bytes, allowMalformed: true);
    }
    final rows = parseDiaryImport(text);
    for (var i = 0; i < rows.length; i++) {
      final cover = rows[i]['cover'];
      if (cover is String) {
        final image = covers[_plain(cover)];
        if (image == null || !validDiaryCover(image)) {
          throw DiaryError(DiaryError.invalidCover, i);
        }
      }
    }
    return DiaryImportFile(rows, covers);
  }

  // names as in the file, with the first folder taken off when every
  // file is in one
  static String _plain(String name) {
    var plain = name.startsWith('./') ? name.substring(2) : name;
    if (plain.startsWith('/')) plain = plain.substring(1);
    return plain;
  }

  /// The image of a work of the file, if it names one that is there
  Uint8List? coverOf(DiaryRow row) {
    final cover = row['cover'];
    return cover is String ? covers[_plain(cover)] : null;
  }

  /// Adds the works to the diary, with their covers: those at [chosen]
  /// places in the file, or all of them
  Future<DiaryImported> apply([Iterable<int>? chosen]) async {
    final diary = Diary.current.value;
    final picked = chosen == null
        ? rows
        : [for (final i in chosen.toList()..sort()) rows[i]];
    final merged = mergeDiaryImport(
        diary.works, diary.entries, picked, Diary.newId, Diary.now());
    final images = <String, List<int>>{
      for (final entry in merged.covers.entries)
        if (covers[_plain(entry.value)] != null)
          entry.key: covers[_plain(entry.value)]!,
    };
    return DiaryImported(
        merged.added, merged.known, await Diary.add(merged, images));
  }
}

/// What adding a file came to: works added, works that were there already,
/// and the way back
class DiaryImported {
  const DiaryImported(this.added, this.known, this.undo);

  final int added, known;
  final Future<void> Function() undo;
}

/// [DiaryImportFile.read] off the UI thread
Future<DiaryImportFile> readDiaryImportFile(Uint8List bytes) =>
    compute(DiaryImportFile.read, bytes);
