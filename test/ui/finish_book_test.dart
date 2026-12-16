import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/finish_book_sheet.dart';
import 'package:openreads/ui/book_screen/widgets/quick_rating.dart';
import 'package:openreads/ui/search_ol_screen/widgets/book_card_ol.dart';
import 'package:openreads/ui/statistics_screen/widgets/reading_goal_card.dart';
import 'harness.dart';

Book _volume(int id) => Book(
    id: id,
    title: '銀河英雄伝説 第$id巻',
    author: '田中 芳樹',
    pages: 320,
    status: id == 1 ? BookStatus.inProgress : BookStatus.forLater,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026));

void main() {
  setUpAll(setUpUi);
  forEachSize('finish is explicit and opening a suggestion is optional',
      (tester, width, scale) async {
    FinishChoice? choice;
    await pumpAt(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  choice = await FinishBookSheet.show(
                      context, _volume(1), _volume(2));
                },
                child: const Text('open'))),
        width: width,
        scale: scale);
    Future<void> open() async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isFalse);
    }

    await open();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    await open();
    await tester.ensureVisible(find.text('読み終えた'));
    await tester.tap(find.text('読み終えた'));
    await tester.pumpAndSettle();
    expect(choice!.rating, isNull);
    expect(choice!.openNext, isFalse);
    await open();
    tester.widget<QuickRating>(find.byType(QuickRating)).onRatingUpdate(4.5);
    await tester.pumpAndSettle();
    expect(find.text('4.5 / 5'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('読み終えた'));
    await tester.tap(find.text('読み終えた'));
    await tester.pumpAndSettle();
    expect(choice!.rating, 45);
    expect(choice!.openNext, isTrue);
  });
  testWidgets('rating without a suggested book', (tester) async {
    await pumpAt(tester, FinishBookSheet(book: _volume(1)),
        width: 320, scale: 2, height: 400);
    expect(find.byType(CheckboxListTile), findsNothing);
  });
  for (final editions in [
    null,
    <String>[],
    ['OL1M']
  ]) {
    testWidgets('sparse search card with editions $editions', (tester) async {
      var added = false;
      await pumpAt(
          tester,
          SingleChildScrollView(
              child: BookCardOL(
                  title: '日本語の長いタイトル',
                  subtitle: null,
                  author: '著者',
                  owned: true,
                  coverKey: null,
                  onChooseEditionPressed: () {},
                  onAddBookPressed: () => added = true,
                  editions: editions,
                  pagesMedian: 128,
                  firstPublishYear: null)),
          width: 320,
          scale: 2);
      expect(find.textContaining('null'), findsNothing);
      expect(find.textContaining('128'), findsOneWidget);
      expect(find.text('版を選択'),
          editions?.isNotEmpty == true ? findsOneWidget : findsNothing);
      await tester.tap(find.text('日本語の長いタイトル'));
      expect(added, isTrue);
    });
  }
  testWidgets('reduced motion shows actual goal values immediately',
      (tester) async {
    await pumpAt(
        tester,
        MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: ReadingGoalCard(
                year: 2026,
                booksValue: 3,
                pagesValue: 500,
                booksTarget: 4,
                pagesTarget: 400,
                setChallenge: (_, __, ___) {})),
        width: 360,
        scale: 1);
    for (final tween in tester.widgetList<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>))) {
      expect(tween.duration, Duration.zero);
    }
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets(
      'book cover flies between different aspect ratios in both directions',
      (tester) async {
    Widget cover(double width, double height) => Hero(
        tag: 'cover',
        flightShuttleBuilder: buildCoverHeroFlight,
        child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
                width: width,
                height: height,
                child: const ColoredBox(color: Colors.indigo))));
    await pumpAt(
        tester,
        Builder(
            builder: (context) => GestureDetector(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            Scaffold(body: Center(child: cover(200, 250))))),
                child: cover(70, 110))),
        width: 360,
        scale: 1);
    await tester.tap(find.byType(Hero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FittedBox), findsWidgets);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Hero)), const Size(200, 250));
    Navigator.pop(tester.element(find.byType(Hero)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Hero)), const Size(70, 110));
  });
}
