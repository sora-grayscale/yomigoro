import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/bulk_scan_screen/bulk_scan_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

class _Shelf extends Fake implements BookCubit {
  @override
  Stream<List<Book>> get allBooks => Stream.value(const []);
}

// not Japanese, so nothing is looked up for them
const _first = '9780141036144';
const _second = '9780306406157';
const _third = '9780262033848';

void main() {
  setUpAll(setUpUi);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    bookCubit = _Shelf();
  });

  Future<void> open(WidgetTester tester,
      {double width = 360, double scale = 1}) async {
    await pumpAt(tester,
        const BulkScanScreen(status: BookStatus.forLater, fromInbox: true),
        width: width, scale: scale);
    await tester.pumpAndSettle();
  }

  List<bool> wanted() => ScanInbox.entries.value.map((e) => e.wanted).toList();
  ShelfTab target(WidgetTester tester) => tester
      .widget<DropdownButton<ShelfTab>>(find.byType(DropdownButton<ShelfTab>))
      .value!;
  final marks = find.textContaining('ほしい · ');

  forEachSize('the wanted books of the inbox are told, until chosen for all',
      (tester, width, scale) async {
    // here, as what it waits for is run with the time of the test
    ScanInbox.resetForTesting();
    await ScanInbox.add([_first], wanted: true);
    await ScanInbox.add([_second]);
    await open(tester, width: width, scale: scale);
    expect(target(tester), ShelfTab.forLater);
    expect(marks, findsOneWidget);
    expect(wanted(), [false, true]);

    await tester.tap(find.byType(DropdownButton<ShelfTab>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ほしい').last);
    await tester.pumpAndSettle();
    expect(target(tester), ShelfTab.wanted);
    expect(marks, findsNWidgets(2));
    expect(wanted(), [true, true]);
  });

  testWidgets('an inbox of wanted books goes to them', (tester) async {
    ScanInbox.resetForTesting();
    await ScanInbox.add([_first, _second], wanted: true);
    await open(tester);
    expect(target(tester), ShelfTab.wanted);
  });

  testWidgets('a book taken off by mistake is put back where it was',
      (tester) async {
    ScanInbox.resetForTesting();
    await ScanInbox.add([_first]);
    await ScanInbox.add([_second], wanted: true);
    await ScanInbox.add([_third]);
    await open(tester);
    await tester.tap(find.byTooltip('リストから外す').at(1));
    await tester.pumpAndSettle();
    expect(find.text('ISBN $_second'), findsNothing);
    expect(ScanInbox.contains(_second), isFalse);

    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(
        ScanInbox.entries.value.map((e) => e.isbn), [_third, _second, _first]);
    expect(wanted(), [false, true, false]);
    double y(String isbn) => tester.getTopLeft(find.text('ISBN $isbn')).dy;
    expect(y(_third), lessThan(y(_second)));
    expect(y(_second), lessThan(y(_first)));
  });
}
