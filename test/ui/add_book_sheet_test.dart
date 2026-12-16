import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/home_screen/widgets/add_book_sheet.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);
  for (final theme in themes.entries) {
    testWidgets('search is the first add action in ${theme.key}',
        (tester) async {
      final tapped = <String>[];
      await pumpAt(
          tester,
          SingleChildScrollView(
              child: AddBookSheet(
            addManually: () => tapped.add('manual'),
            searchInOpenLibrary: () => tapped.add('search'),
            scanBarcode: () => tapped.add('scan'),
          )),
          width: 320,
          scale: 2,
          theme: theme.value);
      final search = find.text('本を検索');
      final manual = find.text('手入力で追加');
      expect(
          tester.getTopLeft(search).dy, lessThan(tester.getTopLeft(manual).dy));
      await tester.tap(search);
      await tester.tap(manual);
      expect(tapped, ['search', 'manual']);
    });
  }
}
