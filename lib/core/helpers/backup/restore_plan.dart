import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/own_covers.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// Read the complete v5 shelf before making any changes to the database.
class RestorePlan {
  RestorePlan._();
  final books = <Book>[];
  final covers = <Uint8List?>[];
  final log = <ReadingLogEntry>[];
  final memos = <BookMemo>[];

  /// The viewing diary, null for a backup without one: the diary of the app
  /// is kept then, e.g. for a backup from before it or from Openreads
  DiaryFile? diary;

  /// The pictures chosen as covers of works, by name
  final diaryCovers = <String, Uint8List>{};
  int missingCovers = 0;

  static RestorePlan read(Directory directory) {
    File file(String name) => File('${directory.path}/$name');
    String? optional(String name) {
      final source = file(name);
      return source.existsSync() ? source.readAsStringSync() : null;
    }

    return parse(
      records: file('books.backup').readAsStringSync(),
      readingLog: optional('reading_log.backup'),
      bookMemos: optional('book_memos.backup'),
      diary: optional(diaryFileName),
      readCover: (id) {
        final cover = file('$id.jpg');
        return cover.existsSync() ? cover.readAsBytesSync() : null;
      },
      readDiaryCover: (name) {
        final cover = file(OwnCovers.backupName(name));
        return cover.existsSync() ? cover.readAsBytesSync() : null;
      },
    );
  }

  // Use the same checks on export, before a file is offered for sharing.
  static RestorePlan parse({
    required String records,
    required String? readingLog,
    required String? bookMemos,
    String? diary,
    required Uint8List? Function(int id) readCover,
    Uint8List? Function(String name)? readDiaryCover,
  }) {
    final plan = RestorePlan._();
    final ids = <int>{};
    for (final row in splitBookRecords(records)) {
      if (row.trim().isEmpty) continue;
      final book = Book.fromJSON(jsonDecode(row));
      final id = book.id;
      if (id == null || !ids.add(id)) {
        throw const FormatException('Invalid book ID');
      }
      Uint8List? bytes;
      if (book.hasCover) {
        book.cover = null;
        bytes = readCover(id);
        if (bytes == null || bytes.isEmpty) {
          bytes = null;
          book.hasCover = false;
          plan.missingCovers++;
        }
      }
      plan.books.add(book);
      plan.covers.add(bytes);
    }

    // Openreads archives can omit these files. A corrupt file must not
    // be mistaken for an empty collection.
    Iterable<Map<String, dynamic>> rows(String name, String? source) sync* {
      if (source == null) return;
      final data = jsonDecode(source);
      if (data is! List) throw FormatException(name);
      for (final row in data) {
        if (row is! Map<String, dynamic> || !ids.contains(row['book_id'])) {
          throw FormatException(name);
        }
        yield row;
      }
    }

    final days = <String>{};
    for (final row in rows('reading_log.backup', readingLog)) {
      final entry = ReadingLogEntry.fromJSON(row);
      if (entry == null ||
          !days.add('${entry.bookId}/${ReadingLogEntry.dayKey(entry.day)}')) {
        throw const FormatException('Invalid reading log');
      }
      plan.log.add(entry);
    }
    for (final row in rows('book_memos.backup', bookMemos)) {
      final memo = BookMemo.fromJSON(row);
      if (memo == null) throw const FormatException('Invalid memo');
      plan.memos.add(memo);
    }
    // a broken diary stops the restore, like a broken file of notes
    if (diary != null) plan.diary = DiaryFile.parse(diary);
    final file = plan.diary;
    if (readDiaryCover != null && file != null) {
      plan.diary = DiaryFile([
        for (final work in file.works) plan._withCover(work, readDiaryCover)
      ], file.entries);
    }
    // a backup of only a diary is fine, of nothing isn't
    if (ids.isEmpty && (plan.diary?.works.isEmpty ?? true)) {
      throw const FormatException('Empty backup');
    }
    return plan;
  }

  /// The work with its picture under a new name, so that none of the phone
  /// is written over. Without one the work keeps the name: the phone may
  /// still have it, else the work has the cover found for it.
  DiaryRow _withCover(
      DiaryRow work, Uint8List? Function(String name) readDiaryCover) {
    final name = diaryOwnCover(work);
    if (name.isEmpty) return work;
    final bytes = readDiaryCover(name);
    if (bytes == null || !isOwnCover(bytes)) {
      missingCovers++;
      return work;
    }
    final fresh = Diary.newId();
    diaryCovers[fresh] = bytes;
    return {...work, 'cover': fresh};
  }

  Future<bool> confirm(BuildContext context) async {
    final deleted = books.where((book) => book.deleted).length;
    return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                  scrollable: true,
                  title: Text(LocaleKeys.restore_backup.tr()),
                  content: Text([
                    LocaleKeys.restore_summary.tr(args: [
                      '${books.length - deleted}',
                      '$deleted',
                      '${log.length}',
                      '${memos.length}'
                    ]),
                    if (diary != null)
                      LocaleKeys.restore_diary_summary.tr(args: [
                        '${diary!.works.length}',
                        '${diary!.entries.length}',
                        '${Diary.current.value.works.length}',
                        '${Diary.current.value.entries.length}',
                      ]),
                    if (missingCovers > 0)
                      LocaleKeys.restore_missing_covers
                          .tr(args: ['$missingCovers']),
                    LocaleKeys.restore_backup_alert_content.tr(),
                  ].join('\n\n')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(LocaleKeys.cancel.tr())),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(LocaleKeys.restore_backup.tr())),
                  ],
                )) ??
        false;
  }
}
