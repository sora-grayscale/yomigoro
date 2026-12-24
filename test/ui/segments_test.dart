import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/common/segments.dart';

void main() {
  Future<int?> pump(WidgetTester tester, double width, double scale) async {
    int? chosen;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: SizedBox(
            width: width,
            child: Segments<int>(
              values: const [0, 1, 2],
              selected: 0,
              text: (value) => const ['one', 'another one', 'three'][value],
              onSelected: (value) => chosen = value,
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('three'));
    expect(tester.takeException(), isNull);
    return chosen;
  }

  testWidgets('side by side while there is room, else below each other',
      (tester) async {
    double y(String text) => tester.getCenter(find.text(text)).dy;

    expect(await pump(tester, 700, 1), 2);
    expect(y('one'), y('three'));

    expect(await pump(tester, 320, 2), 2);
    expect(y('one'), lessThan(y('another one')));
    expect(y('another one'), lessThan(y('three')));
  });
}
