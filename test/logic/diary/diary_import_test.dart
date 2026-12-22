import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_import.dart';
import 'package:openreads/logic/diary/diary_rules.dart';

// the same cases as core/diary in Go
final _cases = jsonDecode(File('core/testdata/diary.json').readAsStringSync())
    as Map<String, dynamic>;

List<DiaryRow> _rows(Object? list) =>
    (list as List).map((row) => (row as Map).cast<String, Object?>()).toList();

void main() {
  test('the shared cases are there', () {
    expect(_cases['imports'], isNotEmpty);
    expect(_cases['import_covers'], isNotEmpty);
    expect(_cases['import_matches'], isNotEmpty);
  });

  group('diaryImportMatches', () {
    for (final c in _cases['import_matches'] as List) {
      test(c['name'], () {
        expect(diaryImportMatches(_rows(c['works']), _rows(c['rows'])), [
          for (final m in c['expect'] as List)
            DiaryImportMatch(m['known'] as String, m['earlier'] as int),
        ]);
      });
    }
  });

  group('validDiaryCover', () {
    for (final c in _cases['import_covers'] as List) {
      test(c['name'], () {
        // the first bytes as given, the rest filled up to the length
        final data = Uint8List(c['length'] as int);
        data.setAll(0, base64Decode(c['head'] as String));
        expect(validDiaryCover(data), c['expect']);
      });
    }
  });

  for (final c in _cases['imports'] as List) {
    test(c['name'], () {
      List<DiaryRow>? rows;
      String code = '';
      Object? errorId;
      try {
        rows = parseDiaryImport(c['text'] as String);
      } on DiaryError catch (error) {
        code = error.code;
        errorId = error.id;
      }
      expect(code, c['error']);
      if (c['error_id'] != null) expect(errorId, c['error_id']);
      final expected = c['expect'];
      if (expected == null) return;

      final ids = (c['ids'] as List).cast<String>();
      var next = 0;
      final got = mergeDiaryImport(_rows(c['works']), _rows(c['entries']),
          rows!, () => ids[next++], c['now'] as String);
      // what is merged must be a valid diary with what was there
      final byId = <String, DiaryRow>{
        for (final w in [..._rows(c['works']), ...got.works])
          w['id'] as String: w,
      };
      validateDiary(
          byId.values.toList(), [..._rows(c['entries']), ...got.entries]);

      expect(got.works, _rows(expected['works']));
      expect(got.entries, _rows(expected['entries']));
      expect(got.covers, (expected['covers'] as Map).cast<String, String>());
      expect(got.added, expected['added']);
      expect(got.known, expected['known']);
    });
  }
}
