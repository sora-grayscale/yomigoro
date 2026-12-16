import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';

void main() {
  test('WebAssembly export restores both books and one merged daily log', () {
    // Downloaded from the web UI after logging 15, then 55 on the same day.
    const path = String.fromEnvironment('WEB_V5_SAMPLE',
        defaultValue: 'core/testdata/web_v5.backup');
    final bytes = File(path).readAsBytesSync();
    final archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
    final folder = Directory.systemTemp.createTempSync('web-shelf');
    addTearDown(() => folder.deleteSync(recursive: true));
    extractArchiveToDiskSync(archive, folder.path, throwOnError: true);
    expect(File('${folder.path}/info.txt').readAsLinesSync()[1],
        'Backup version: 5');
    final plan = RestorePlan.read(folder);
    expect(plan.books.map((b) => b.title), ['銀河鉄道の夜', '雪国']);
    expect(plan.books.first.status, BookStatus.inProgress);
    expect(plan.books.first.currentPage, 55);
    expect(plan.books.last.status, BookStatus.forLater);
    expect(plan.log.single.bookId, plan.books.first.id);
    expect(plan.log.single.fromPage, 0);
    expect(plan.log.single.toPage, 55);
  });
}
