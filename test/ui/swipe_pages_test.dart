import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/common/swipe_pages.dart';

void main() {
  late ValueNotifier<int> at;
  setUp(() => at = ValueNotifier(0));

  // selected as text, and with a list going sideways, as the pages are
  Widget app({bool still = false}) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: SelectionArea(
          child: ValueListenableBuilder<int>(
            valueListenable: at,
            builder: (_, value, __) => SwipePages<int>(
              values: const [0, 1, 2],
              selected: value,
              onSelected: (value) => at.value = value,
              builder: (_, value) => Column(children: [
                Text('page $value'),
                SizedBox(
                  height: 100,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < 20; i++)
                        SizedBox(width: 100, child: Text('item $i')),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  double page(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!;

  for (final still in [false, true]) {
    testWidgets('chosen and swiped agree, animations ${still ? 'off' : 'on'}',
        (tester) async {
      await tester.pumpWidget(app(still: still));
      for (final to in [1, 2, 0, 2, 1, 0]) {
        at.value = to;
        await tester.pumpAndSettle();
        expect([at.value, page(tester)], [to, to]);
      }
      await tester.flingFrom(
          const Offset(400, 400), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect([at.value, page(tester)], [1, 1]);
      expect(find.text('page 1'), findsOneWidget);
    });
  }

  testWidgets('chosen again before the first is there', (tester) async {
    await tester.pumpWidget(app());
    at.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    at.value = 0;
    await tester.pumpAndSettle();
    expect([at.value, page(tester)], [0, 0]);
    await tester.flingFrom(const Offset(400, 400), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect([at.value, page(tester)], [1, 1]);
  });

  testWidgets('caught on its way and pulled back', (tester) async {
    await tester.pumpWidget(app());
    at.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final finger = await tester.startGesture(const Offset(400, 400));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(page(tester), 0);
    expect(at.value, 0);
  });

  testWidgets('a list going sideways is scrolled itself', (tester) async {
    await tester.pumpWidget(app());
    await tester.fling(find.byType(ListView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect([at.value, page(tester)], [0, 0]);
    expect(find.text('item 0'), findsNothing);
  });

  testWidgets('a page kept is as it was left', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<int>(
        valueListenable: at,
        builder: (_, value, __) => SwipePages<int>(
          values: const [0, 1],
          selected: value,
          onSelected: (value) => at.value = value,
          keep: true,
          builder: (_, value) => ListView(children: [
            for (var i = 0; i < 50; i++)
              SizedBox(height: 100, child: Text('$value: $i')),
          ]),
        ),
      ),
    ));
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('0: 0'), findsNothing);
    at.value = 1;
    await tester.pumpAndSettle();
    expect(find.text('1: 0'), findsOneWidget);
    at.value = 0;
    await tester.pumpAndSettle();
    expect(find.text('0: 0'), findsNothing);
    expect(find.text('0: 11'), findsOneWidget);
  });
}
