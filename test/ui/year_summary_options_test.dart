import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/common/segments.dart';
import 'package:openreads/ui/year_summary_screen/year_summary_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

void main() {
  setUpAll(() async {
    await setUpUi();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  forEachSize('the options of the image open', (tester, width, scale) async {
    await pumpAt(
      tester,
      EasyLocalization(
        supportedLocales: const [ja],
        path: 'assets/translations',
        startLocale: ja,
        child: const YearSummaryScreen(
          year: 2026,
          books: [],
          finishedBooks: 0,
          finishedPages: 0,
        ),
      ),
      width: width,
      scale: scale,
    );
    await tester.tap(find.byType(IconButton).last);
    await tester.pumpAndSettle();
    expect(find.byType(Segments<Brightness>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
