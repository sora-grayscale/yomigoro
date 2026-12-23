import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_next.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/diary/diary_year.dart';

// the same cases as core/diary in Go
final _cases = jsonDecode(File('core/testdata/diary.json').readAsStringSync())
    as Map<String, dynamic>;

List<DiaryRow> _rows(Object? list) =>
    (list as List).map((row) => (row as Map).cast<String, Object?>()).toList();

void main() {
  test('the shared cases are there', () {
    for (final key in [
      'validation',
      'summaries',
      'timeline',
      'files',
      'fold',
      'ordinals',
      'works_order',
      'suggest',
      'same',
      'folded_notes',
      'kinds',
      'fresh',
      'months',
      'years',
      'wanted',
      'share',
      'same_shared',
      'next_part',
      'continuing',
    ]) {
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

  test('diaryFold', () {
    for (final c in _cases['fold'] as List) {
      expect(diaryFold(c['text']), c['expect'], reason: c['text'] as String);
    }
  });

  group('diaryOrdinals', () {
    for (final c in _cases['ordinals'] as List) {
      test(c['name'], () {
        expect(diaryOrdinals(_rows(c['entries'])), c['expect']);
      });
    }
  });

  group('diaryWorkOrder', () {
    for (final c in _cases['works_order'] as List) {
      test(c['name'], () {
        final works = _rows(c['works']);
        final entries = _rows(c['entries']).reversed.toList();
        expect(diaryWorkOrder(works, entries), c['order']);
        // the order doesn't depend on the order rows come in
        expect(diaryWorkOrder(works.reversed, entries), c['order']);
      });
    }
  });

  group('diarySuggest', () {
    for (final c in _cases['suggest'] as List) {
      test(c['name'], () {
        expect(
          diarySuggest(_rows(c['works']), _rows(c['entries']),
              c['typed'] as String, c['limit'] as int),
          c['expect'],
        );
      });
    }
  });

  group('diarySame', () {
    for (final c in _cases['same'] as List) {
      test(c['name'], () {
        expect(
          diarySame(
              _rows(c['works']), _rows(c['entries']), c['typed'] as String),
          c['expect'],
        );
      });
    }
  });

  group('diaryFoldedNotes', () {
    for (final c in _cases['folded_notes'] as List) {
      test(c['name'], () {
        final entries = _rows(c['entries']);
        expect(diaryFoldedNotes(entries), c['expect']);
        expect(diaryFoldedNotes(entries.reversed), c['expect']);
      });
    }
  });

  group('diaryKind', () {
    final kinds = _cases['kinds'] as Map;
    test('the kinds', () => expect(diaryKinds, kinds['list']));
    for (final c in kinds['works'] as List) {
      test(c['name'], () {
        final work = (c['work'] as Map).cast<String, Object?>();
        expect(diaryKind(work), c['kind']);
        expect(diaryEpisodic(work), c['episodic']);
      });
    }
  });

  test('what friends are told', () {
    for (final c in _cases['share'] as List) {
      final shared = diaryShare(
        DiaryFile(_rows(c['works']), _rows(c['entries'])),
        c['today'] as String,
        seen: c['seen'] as bool,
        wanted: c['wanted'] as bool,
      );
      expect([for (final work in shared) work.toJson()], c['expect'],
          reason: c['name'] as String);
    }
  });

  test('the same work of two diaries', () {
    SharedWork work(Map json) => SharedWork(
          title: json['title'] as String,
          kind: json['kind'] as String,
          year: json['year'] as int?,
          wikidata: json['wikidata'] as String?,
        );
    for (final c in _cases['same_shared'] as List) {
      final a = work(c['a'] as Map), b = work(c['b'] as Map);
      expect([
        sameSharedWork(a, b),
        sameSharedWork(b, a)
      ], [
        c['expect'],
        c['expect']
      ], reason: c['name'] as String);
    }
  });

  test('diaryNextPart', () {
    for (final c in _cases['next_part'] as List) {
      expect(diaryNextPart(c['part'] as String), c['expect'],
          reason: c['part'] as String);
    }
  });

  group('diaryContinuing', () {
    for (final c in _cases['continuing'] as List) {
      test(c['name'], () {
        final works = _rows(c['works']), entries = _rows(c['entries']);
        final going =
            diaryContinuing(works, entries.reversed, c['today'] as String);
        expect([
          for (final one in going) {'id': one.id, 'part': one.part}
        ], c['expect']);
        for (final one in going) {
          final work = works.firstWhere((work) => work['id'] == one.id);
          expect(diaryNext(work, entries, c['today'] as String), one.part);
        }
      });
    }
  });

  group('diaryWanted', () {
    for (final c in _cases['wanted'] as List) {
      test(c['name'], () {
        expect(
            diaryWanted(_rows(c['works']), _rows(c['entries'])), c['expect']);
      });
    }
  });

  group('DiaryYear', () {
    for (final c in _cases['years'] as List) {
      test(c['name'], () {
        final entries = _rows(c['entries']);
        expect(diaryYears(entries), c['years']);
        for (final seen in (c['seen'] as Map).entries) {
          expect(
              DiaryYear.of(_rows(c['works']), entries, seen.key as String)
                  .toJSON(),
              seen.value,
              reason: '${seen.key}');
        }
      });
    }
  });

  group('diaryMonths', () {
    for (final c in _cases['months'] as List) {
      test(c['name'], () {
        final entries = _rows(c['entries']);
        expect(diaryMonths(entries), c['months']);
        expect(diaryMonth(entries, c['month'] as String), c['days']);
      });
    }
  });

  group('diaryFresh', () {
    for (final c in _cases['fresh'] as List) {
      test(c['name'], () {
        final found = [
          for (final f in c['found'] as List)
            DiaryFoundWork((f['work'] as Map).cast<String, Object?>(),
                (f['names'] as List).cast<String>()),
        ];
        expect(
          diaryFresh(
                  _rows(c['works']), (c['shown'] as List).cast<String>(), found)
              .map((row) => row.toJson())
              .toList(),
          c['expect'],
        );
      });
    }
  });
}
