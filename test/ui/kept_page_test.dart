import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          TextButton(
            onPressed: () => setState(() => taps++),
            child: Text('taps $taps'),
          ),
          for (var i = 0; i < 50; i++) SizedBox(height: 80, child: Text('$i')),
        ],
      );
}

/// Never gone to, so never built
class _Never extends StatelessWidget {
  const _Never();

  @override
  Widget build(BuildContext context) => throw StateError('built');
}

Widget _page({required bool other}) => MaterialApp(
      home: Scaffold(
        body: KeptPages(
          index: other ? 1 : 0,
          pages: [
            const _Counter(),
            ListView(
              children: [
                const Hero(tag: 'shared', child: Text('other page')),
                for (var i = 0; i < 50; i++)
                  SizedBox(height: 80, child: Text('other $i')),
              ],
            ),
            const _Never(),
          ],
        ),
      ),
    );

void main() {
  testWidgets('the kept page is as it was when shown again', (tester) async {
    await tester.pumpWidget(_page(other: false));
    await tester.tap(find.text('taps 0'));
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final scrolled =
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
    expect(scrolled, greaterThan(0));

    await tester.pumpWidget(_page(other: true));
    expect(find.text('other page'), findsOneWidget);
    // hidden: not hit
    expect(find.text('taps 1', skipOffstage: true), findsNothing);
    // a tap goes to the page shown, not to the hidden one under it
    await tester.tap(find.text('other page'));
    // the page's scrolling (e.g. a status bar tap) moves only what's shown
    final primary =
        PrimaryScrollController.of(tester.element(find.byType(KeptPages)));
    expect(primary.positions.length, 1);
    final heroModes =
        tester.widgetList<HeroMode>(find.byType(HeroMode, skipOffstage: false));
    expect(heroModes.map((e) => e.enabled), [false, true]);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final other =
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;
    expect(other, greaterThan(0));

    await tester.pumpWidget(_page(other: false));
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      scrolled,
    );
    expect(primary.positions.length, 1);
    await tester.drag(find.byType(ListView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.text('taps 1'), findsOneWidget);

    // the other one is kept too
    await tester.pumpWidget(_page(other: true));
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      other,
    );
  });

  testWidgets('what changes while hidden is built once it is shown',
      (tester) async {
    final number = ValueNotifier(0);
    addTearDown(number.dispose);
    var built = 0;
    Widget page(int index) => MaterialApp(
          home: KeptPages(index: index, pages: [
            ValueListenableBuilder<int>(
              valueListenable: number,
              builder: (_, value, __) => WhenShown(builder: (_) {
                built++;
                return Text('number $value');
              }),
            ),
            const Text('other'),
          ]),
        );
    await tester.pumpWidget(page(0));
    number.value = 1;
    await tester.pump();
    expect(find.text('number 1'), findsOneWidget);
    await tester.pumpWidget(page(1));
    final before = built;
    number.value = 2;
    await tester.pump();
    number.value = 3;
    await tester.pump();
    expect(built, before);
    await tester.pumpWidget(page(0));
    expect(find.text('number 3'), findsOneWidget);
  });

  testWidgets('a page is built again when come back to, not before',
      (tester) async {
    final there = ValueNotifier(false);
    addTearDown(there.dispose);
    var built = 0;
    final pages = [
      ValueListenableBuilder<bool>(
        valueListenable: there,
        builder: (_, value, __) => value
            ? WhenShown(builder: (_) => Text('built ${++built}'))
            : const SizedBox(),
      ),
      const Text('other'),
    ];
    Widget page(int index) =>
        MaterialApp(home: KeptPages(index: index, pages: pages));
    // left before there was anything to show
    await tester.pumpWidget(page(0));
    await tester.pumpWidget(page(1));
    there.value = true;
    await tester.pump();
    expect(built, 0);
    await tester.pumpWidget(page(0));
    expect(find.text('built 1'), findsOneWidget);
    // nothing changed but the day, maybe
    await tester.pumpWidget(page(1));
    expect(built, 1);
    await tester.pumpWidget(page(0));
    expect(find.text('built 2'), findsOneWidget);
  });
}
