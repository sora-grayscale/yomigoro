import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/model/ol_edition_result.dart';
import 'package:openreads/ui/search_ol_editions_screen/widgets/widgets.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  Widget grid(Future<OLEditionResult> Function(String) get,
          {bool covers = false}) =>
      Column(children: [
        OLEditionsGrid(
          editions: const ['a', 'b', 'c'],
          onlyEditionsWithCovers: covers,
          saveEdition: ({required result, required cover, work}) {},
          getEdition: get,
        ),
      ]);

  testWidgets('no connection is told, and tried again', (tester) async {
    var online = false;
    await pumpAt(
        tester,
        grid((key) async => online
            ? OLEditionResult(title: '版 $key')
            : throw Exception('offline')),
        width: 360,
        scale: 1);
    await tester.pumpAndSettle();
    expect(find.text('版を読み込めませんでした'), findsOneWidget);
    online = true;
    await tester.tap(find.text('もう一度試す'));
    await tester.pumpAndSettle();
    for (final key in ['a', 'b', 'c']) {
      expect(find.text('版 $key'), findsOneWidget);
    }
  });

  testWidgets('after an error the rest goes on from it', (tester) async {
    var online = false;
    final asked = <String>[];
    await pumpAt(tester, grid((key) async {
      asked.add(key);
      if (key == 'b' && !online) throw Exception('offline');
      return OLEditionResult(title: '版 $key');
    }), width: 360, scale: 1);
    await tester.pumpAndSettle();
    expect(find.text('版 a'), findsOneWidget);
    online = true;
    await tester.tap(find.text('もう一度試す'));
    await tester.pumpAndSettle();
    expect(find.text('版 c'), findsOneWidget);
    expect(asked, ['a', 'b', 'b', 'c']);
  });

  testWidgets('no edition with a cover is left out', (tester) async {
    final asked = <String>[];
    await pumpAt(
        tester,
        grid((key) async {
          asked.add(key);
          return OLEditionResult(title: '版 $key', covers: const []);
        }, covers: true),
        width: 360,
        scale: 1);
    await tester.pumpAndSettle();
    expect(asked, ['a', 'b', 'c']);
    expect(find.text('結果は見つかりませんでした'), findsOneWidget);
  });
}
