import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/welcome_screen/widgets/welcome_page_text.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  forEachSize('all of a page of the welcome can be read',
      (tester, width, scale) async {
    await pumpAt(
      tester,
      WelcomePageText(
        descriptions: [for (var i = 0; i < 3; i++) '説明の文です。' * 8],
        image: const Icon(Icons.code, size: 60),
      ),
      width: width,
      scale: scale,
      height: 390,
    );
    await tester.ensureVisible(find.byType(Icon));
    await tester.pumpAndSettle();
    expect(find.byType(Icon).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
