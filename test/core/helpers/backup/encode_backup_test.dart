import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/backup/backup_export.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/model/book.dart';

BackupContents _contents(String title, {String version = '1'}) =>
    BackupContents(
      books: encodeBookRecord(Book(
        id: 3,
        title: title,
        author: '夏目 漱石',
        status: BookStatus.read,
        hasCover: true,
        readings: [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026),
      ).toJSON()),
      challengeTargets: null,
      readingLog: '[]',
      memos: '[]',
      diary: const DiaryFile([], []).toText(),
      covers: {
        '3.jpg': Uint8List.fromList([1, 2, 3])
      },
      diaryCovers: const {},
      info: 'App version: $version\nBackup version: 5',
    );

void main() {
  test('a backup is read back whole', () {
    final directory = Directory.systemTemp.createTempSync('yomigoro-backup');
    addTearDown(() => directory.deleteSync(recursive: true));
    extractArchiveToDiskSync(
        ZipDecoder().decodeBytes(encodeBackup(_contents('こころ')).bytes),
        directory.path);
    final plan = RestorePlan.read(directory);
    expect(plan.books.single.title, 'こころ');
    expect(plan.covers.single, [1, 2, 3]);
    expect(File('${directory.path}/info.txt').readAsStringSync(),
        endsWith('Backup version: 5'));
  });

  test('its content is the same for the same records only', () {
    final content = encodeBackup(_contents('こころ')).content;
    // an update of the app is not a change of the records
    expect(encodeBackup(_contents('こころ', version: '2')).content, content);
    expect(encodeBackup(_contents('門')).content, isNot(content));
  });
}
