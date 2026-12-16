import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:openreads/core/helpers/book_validation.dart';

void main() {
  test('WebAssembly export restores both books and one merged daily log', () {
    // Downloaded from the web UI after logging 15, then 55 on the same day.
    const path = String.fromEnvironment('WEB_V5_SAMPLE',
        defaultValue: 'core/testdata/web_v5.backup');
    final plan = restore(path);
    expect(plan.books.map((b) => b.title), ['銀河鉄道の夜', '雪国']);
    expect(plan.books.first.status, BookStatus.inProgress);
    expect(plan.books.first.currentPage, 55);
    expect(plan.books.last.status, BookStatus.forLater);
    expect(plan.log.single.bookId, plan.books.first.id);
    expect(plan.log.single.fromPage, 0);
    expect(plan.log.single.toPage, 55);
  });

  test('Web corrections keep progress and the finished shelf on mobile', () {
    final plan = restore('core/testdata/web_details.backup');
    final book = plan.books.first;
    expect(book.title, '銀河鉄道の夜 新版');
    expect(book.author, '宮澤賢治');
    expect(book.pages, 200);
    expect(book.currentPage, 15);
    expect(book.status, BookStatus.inProgress);
    expect(plan.log.single.bookId, book.id);
    expect(plan.log.single.toPage, 15);
    expect(plan.books.last.author, '川端康成');
    expect(plan.books.last.status, BookStatus.read);
    expect(plan.books.last.readings, isEmpty);
  });

  test('Web export keeps dated and undated finishes separate', () {
    final plan = restore('core/testdata/web_finished.backup');
    expect(plan.books, hasLength(3));
    final today = plan.books.first;
    expect(today.status, BookStatus.read);
    expect(today.currentPage, isNull);
    expect(today.readings.single.finishDate, DateTime(2026, 12, 16));
    expect(plan.books.last.status, BookStatus.read);
    expect(plan.books.last.readings, isEmpty);
    expect(plan.books.last.author, isEmpty);
    expect(validateBook(plan.books.last, originallyAnonymous: true), isNull);
    expect(plan.log.single.toPage, 55);
  });
}

RestorePlan restore(String path) {
  final bytes = File(path).readAsBytesSync();
  final archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
  final folder = Directory.systemTemp.createTempSync('web-shelf');
  addTearDown(() => folder.deleteSync(recursive: true));
  extractArchiveToDiskSync(archive, folder.path, throwOnError: true);
  expect(File('${folder.path}/info.txt').readAsLinesSync()[1],
      'Backup version: 5');
  return RestorePlan.read(folder);
}
