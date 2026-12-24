import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/ui/home_screen/widgets/hiding_bars.dart';

void main() {
  Widget app(BarsHidden hidden, {int items = 60}) => MaterialApp(
        home: Scaffold(
          extendBodyBehindAppBar: true,
          appBar: HidingAppBar(
            hidden: hidden,
            child: AppBar(title: const Text('shelf')),
          ),
          body: NotificationListener<ScrollNotification>(
            onNotification: hidden.onScroll,
            child: ListView.builder(
              itemCount: items,
              itemBuilder: (_, i) => SizedBox(height: 48, child: Text('$i')),
            ),
          ),
          bottomNavigationBar: FoldingBar(
            hidden: hidden,
            child: const SizedBox(height: 80, child: Text('nav')),
          ),
        ),
      );

  testWidgets('the bars go on scrolling down and come back on scrolling up',
      (tester) async {
    final hidden = BarsHidden();
    await tester.pumpWidget(app(hidden));
    expect(hidden.value, isFalse);
    final before = tester.getSize(find.byType(FoldingBar));

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(hidden.value, isTrue);
    // the bottom bar folded, the app bar slid out of the screen
    expect(
      tester.getSize(find.byType(FoldingBar)).height,
      lessThan(before.height),
    );
    expect(tester.getTopLeft(find.text('shelf')).dy, lessThan(0));

    await tester.drag(find.byType(ListView), const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(hidden.value, isFalse);
    expect(tester.getTopLeft(find.text('shelf')).dy, greaterThan(0));
  });

  testWidgets('a list that fits the screen keeps the bars', (tester) async {
    final hidden = BarsHidden();
    await tester.pumpWidget(app(hidden, items: 14));
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(hidden.value, isFalse);
  });

  testWidgets('reaching the end brings the bars back', (tester) async {
    final hidden = BarsHidden();
    await tester.pumpWidget(app(hidden));
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(hidden.value, isTrue);
    await tester.fling(find.byType(ListView), const Offset(0, -4000), 3000);
    await tester.pumpAndSettle();
    expect(hidden.value, isFalse);
  });

  testWidgets('a page folds its own bar with the bars of the home screen',
      (tester) async {
    final hidden = BarsHidden();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BarsScope(
          hidden: hidden,
          child: Builder(
            builder: (context) => Column(children: [
              FoldingBar(
                hidden: BarsScope.maybeOf(context)!,
                child: const SizedBox(height: 48, child: Text('tabs')),
              ),
              const Expanded(child: SizedBox()),
            ]),
          ),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(FoldingBar)).height, 48);

    hidden.value = true;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FoldingBar)).height, 0);

    hidden.value = false;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FoldingBar)).height, 48);
  });
}
