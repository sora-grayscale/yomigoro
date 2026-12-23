import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  testWidgets('a cover taken away goes before another is found',
      (tester) async {
    const id = 'a1b2c3d4-0000-4000-8000-000000000001';
    final folder = Directory.systemTemp.createTempSync('own-cover');
    addTearDown(() {
      DiaryCovers.ownDirectory = null;
      folder.deleteSync(recursive: true);
    });
    DiaryCovers.ownDirectory = folder;
    await tester.runAsync(() =>
        DiaryCovers.setOwn(id, img.encodeJpg(img.Image(width: 2, height: 3))));
    const cover = DiaryCoverImage(
        work: {'id': id, 'title': 'x', 'external_ids': <String, Object?>{}},
        width: 100);
    await pumpAt(tester, cover, width: 360, scale: 1);
    expect(find.byType(Image), findsOneWidget);
    // the file is deleted in real time; nothing else is waited for
    await tester.runAsync(() => DiaryCovers.removeOwn(id));
    await tester.pump();
    expect(find.byType(Image), findsNothing);

    // on a page left, it's looked for once that is come back to
    Widget pages(int index) =>
        KeptPages(index: index, pages: const [cover, Text('other')]);
    await pumpAt(tester, pages(0), width: 360, scale: 1);
    await pumpAt(tester, pages(1), width: 360, scale: 1);
    await tester.runAsync(() =>
        DiaryCovers.setOwn(id, img.encodeJpg(img.Image(width: 2, height: 3))));
    await tester.pump();
    expect(find.byType(Image, skipOffstage: false), findsNothing);
    await pumpAt(tester, pages(0), width: 360, scale: 1);
    expect(find.byType(Image), findsOneWidget);
  });
}
