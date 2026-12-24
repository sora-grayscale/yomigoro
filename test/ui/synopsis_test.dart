import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/common/synopsis.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  final long = '先生と呼ばれる人と私は、鎌倉の海で出会った。' * 12;

  forEachSize('three lines, then all of it', (tester, width, scale) async {
    await pumpAt(
        tester,
        SingleChildScrollView(
            child: Synopsis(
                title: 'あらすじ', text: long, source: 'TMDB', onSource: () {})),
        width: width,
        scale: scale);
    final short = tester.getSize(find.text(long)).height;
    await tester.tap(find.text('つづきを読む'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text(long)).height, greaterThan(short));
    expect(find.text('閉じる'), findsOneWidget);
    expect(find.text('出典 TMDB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short one is whole', (tester) async {
    await pumpAt(tester, const Synopsis(title: 'あらすじ', text: '短い。'),
        width: 360, scale: 1);
    expect(find.text('短い。'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('folded, nothing is told until asked for', (tester) async {
    await pumpAt(
        tester, const Synopsis(title: '内容紹介', text: '犯人は', folded: true),
        width: 360, scale: 1);
    expect(find.text('犯人は'), findsNothing);
    await tester.tap(find.text('内容紹介を表示'));
    await tester.pumpAndSettle();
    expect(find.text('犯人は'), findsOneWidget);
  });
}
