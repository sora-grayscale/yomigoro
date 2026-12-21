import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_rules.dart';

// the same cases as core/diary in Go
final _cases = jsonDecode(File('core/testdata/diary.json').readAsStringSync())
    as Map<String, dynamic>;

List<DiaryRow> _rows(Object? list) =>
    (list as List).map((row) => (row as Map).cast<String, Object?>()).toList();

void main() {
  test('the shared cases are there', () {
    for (final key in ['validation', 'summaries', 'timeline', 'files']) {
      expect(_cases[key], isNotEmpty, reason: key);
    }
  });

  group('validateDiary', () {
    for (final c in _cases['validation'] as List) {
      test(c['name'], () {
        String code = '';
        try {
          validateDiary(_rows(c['works']), _rows(c['entries']));
        } on DiaryError catch (error) {
          code = error.code;
        }
        expect(code, c['error']);
      });
    }
  });

  group('DiaryFile.parse', () {
    for (final c in _cases['files'] as List) {
      test(c['name'], () {
        String code = '';
        try {
          DiaryFile.parse(c['text'] as String);
        } on DiaryError catch (error) {
          code = error.code;
        }
        expect(code, c['error']);
      });
    }
  });

  test('unknown fields are kept when the file is written back', () {
    const text = '{"version":1,"works":[{"id":"a1b2c3d4-0000-4000-8000-'
        '000000000001","kind":"movie","title":"t","stage":{"floor":2},'
        '"year":2001,"created":"2026-12-21T01:00:00Z",'
        '"updated":"2026-12-21T01:00:00Z"}],"entries":[]}';
    expect(jsonDecode(DiaryFile.parse(text).toText()), jsonDecode(text));
  });

  group('DiarySummary', () {
    for (final c in _cases['summaries'] as List) {
      test(c['name'], () {
        expect(DiarySummary.of(_rows(c['entries'])).toJSON(), c['expect']);
      });
    }
  });

  group('diaryTimeline', () {
    for (final c in _cases['timeline'] as List) {
      test(c['name'], () {
        final entries = _rows(c['entries']);
        List<Object?> ids(List<DiaryRow> rows) =>
            diaryTimeline(rows).map((e) => e['id']).toList();

        expect(ids(entries), c['order']);
        // the order doesn't depend on the order entries come in
        expect(ids(entries.reversed.toList()), c['order']);
      });
    }
  });

  test('validDiaryDate', () {
    const dates = {
      '2024-02-29': true,
      '2026': true,
      '2026-01': true,
      '2026-00': false,
      '2026-1-1': false,
      '26': false,
      '': false,
      '２０２６': false,
    };
    dates.forEach((date, valid) {
      expect(validDiaryDate(date), valid, reason: date);
    });
  });
}
