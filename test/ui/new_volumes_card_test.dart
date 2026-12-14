import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/new_volumes.dart';
import 'package:openreads/logic/ja/new_volumes_checker.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/wanted_screen/new_volumes_card.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  final library = [
    for (final v in [1, 2])
      Book(
        title: '転生したらスライムだった件 異聞～魔国暮らしのトリニティ～ $v',
        author: '伏瀬',
        status: BookStatus.read,
        readings: [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026),
      ),
  ];

  forEachSize('the volumes found fit', (tester, width, scale) async {
    final checker = NewVolumesChecker.instance..reset();
    addTearDown(checker.reset);
    checker
      ..lastChecked = DateTime(2026, 12, 14)
      ..found.add(FoundVolume(
        seriesKey: seriesToCheck(library).single.key,
        volume: 3,
        title: '転生したらスライムだった件 異聞～魔国暮らしのトリニティ～',
        subtitle: '3',
        isbn: '9784065000000',
        publicationDate: '2099-01-09',
      ));
    await pumpAt(
      tester,
      SingleChildScrollView(child: NewVolumesCard(library: library)),
      width: width,
      scale: scale,
    );
    expect(find.textContaining('2099-01-09 発売予定'), findsOneWidget);
    expect(find.textContaining('まだ探していないシリーズ: 1'), findsOneWidget);
    expect(find.byTooltip('表示しない'), findsOneWidget);
  });
}
