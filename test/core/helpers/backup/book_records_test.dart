import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';

void main() {
  final books = [
    {
      'id': 1,
      'title': '一冊目',
      'notes': r'引用 "と\ @@@@@ }|||||{',
      'tags': '非公開|||||小説'
    },
    {'id': 2, 'title': '二冊目', 'notes': '😀 }@@@@@{\nメモ @@@@@@@@@@'},
    {'id': 3, 'title': '三冊目', 'notes': r'\"@@@@@', 'tags': null},
  ];
  test('new records survive the original Openreads split and JSON decoder', () {
    final data = books.map(encodeBookRecord).join('@@@@@');
    expect(data.replaceAll('}|||||{', '}@@@@@{').split('@@@@@').map(jsonDecode),
        books);
    expect(splitBookRecords(data).map(jsonDecode), books);
  });
  for (final separator in ['@@@@@', '|||||']) {
    test('old records with embedded delimiters and quotes using $separator',
        () {
      final data = books.map(jsonEncode).join(separator);
      expect(splitBookRecords(data).map(jsonDecode), books);
    });
  }
  test('empty records can be skipped without losing adjacent records', () {
    expect(
        splitBookRecords('@@@@@{}@@@@@@@@@@{}@@@@@'), ['', '{}', '', '{}', '']);
  });
  test('an unterminated field cannot swallow subsequent records', () {
    expect(
        () => splitBookRecords('{"id":1}@@@@@{"notes":"broken}@@@@@{"id":3}'),
        throwsFormatException);
  });
}
