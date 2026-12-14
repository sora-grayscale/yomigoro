import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/next_to_read.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/next_to_read_header.dart';

import 'harness.dart';

Book _book(String title, {int? pages}) => Book(
      title: title,
      author: '著者',
      status: BookStatus.forLater,
      pages: pages,
      readings: [],
      dateAdded: DateTime(2024, 1, 1),
      dateModified: DateTime(2024, 1, 1),
    );

void main() {
  setUpAll(setUpUi);

  final picks = [
    NextPick(_book('転生したらスライムだった件 12'), NextReason.continueSeries),
    NextPick(_book('カラマーゾフの兄弟 上 ドストエフスキー新訳決定版'), NextReason.waitingLong),
    NextPick(_book('こころ', pages: 120), NextReason.short),
  ];

  forEachSize('the picks fit', (tester, width, scale) async {
    await pumpAt(
      tester,
      CustomScrollView(slivers: [
        SliverToBoxAdapter(child: NextToReadPicks(picks: picks)),
      ]),
      width: width,
      scale: scale,
    );
    expect(find.text('こころ'), findsOneWidget);
  });
}
