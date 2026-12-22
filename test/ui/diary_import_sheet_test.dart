import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_import_file.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_import_sheet.dart';

// a 1x1 PNG
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

void main() {
  const known = 'a1b2c3d4-0000-4000-8000-000000000001';

  setUp(() {
    Diary.current.value = DiaryFile([
      {
        'id': known,
        'kind': 'movie',
        'title': 'セッション',
        'year': 2014,
        'created': '2026-12-21T01:00:00Z',
        'updated': '2026-12-21T01:00:00Z',
      }
    ], const []);
  });
  tearDown(() => Diary.current.value = const DiaryFile([], []));

  testWidgets('new works are ticked, repeats are not, known ones are told',
      (tester) async {
    final file = DiaryImportFile([
      {'kind': 'movie', 'title': 'レオン', 'year': 1994, 'cover': 'leon.png'},
      {'kind': 'movie', 'title': 'Whiplash', 'original_title': 'セッション'},
      {'kind': 'movie', 'title': 'ﾚｵﾝ', 'year': 1994},
    ], {
      'leon.png': Uint8List.fromList(_png)
    });
    Set<int>? chosen;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              chosen = await showDiaryImportSheet(context, file),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final boxes = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .map((tile) => tile.value)
        .toList();
    expect(boxes, [true, true, false]);
    expect(find.textContaining('diary_import_repeat'), findsOneWidget);
    expect(find.textContaining('diary_import_known'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(chosen, {0, 1});
  });
}
