import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/resources/repository.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

import 'harness.dart';

Book _at(int? page) => Book(
      id: 1,
      title: 'こころ',
      author: '夏目漱石',
      status: BookStatus.inProgress,
      readings: [],
      pages: 378,
      currentPage: page,
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

class _Repo extends Fake implements Repository {
  _Repo(this.rows, this.page);

  List<ReadingLogEntry> rows;
  int page;
  bool fails = false;

  @override
  Future<void> savePage(int bookId, int page, DateTime day) async {
    if (fails) throw StateError('full');
    final from = rows
        .where((e) => e.day == day)
        .fold(this.page, (int page, e) => e.fromPage);
    rows = [
      ...rows.where((e) => e.day != day),
      ReadingLogEntry(bookId: bookId, day: day, fromPage: from, toPage: page),
    ];
    this.page = page;
  }

  @override
  Future<List<ReadingLogEntry>> getReadingLog() async => rows;
}

class _Shelf extends Fake implements BookCubit {
  @override
  Future<void> refreshReadingPage(int id) async {}
}

void main() {
  setUpAll(setUpUi);

  late _Repo repo;
  final now = DateTime.now();

  setUp(() async {
    bookCubit = _Shelf();
    repo = _Repo([
      for (final ago in [3, 2, 1])
        ReadingLogEntry(
          bookId: 1,
          day: DateTime(now.year, now.month, now.day - ago),
          fromPage: 100 - ago * 20,
          toPage: 120 - ago * 20,
        ),
    ], 100);
    ReadingLog.repository = repo;
    await ReadingLog.load();
  });

  tearDown(() {
    ReadingLog.repository = null;
    ReadingLog.entries.value = const [];
  });

  Future<BuildContext> pump(WidgetTester tester) async {
    await pumpAt(tester, const Text('ページ'), width: 360, scale: 1);
    return tester.element(find.text('ページ'));
  }

  testWidgets('the first of a day tells the most, the later ones little',
      (tester) async {
    final context = await pump(tester);
    await recordPage(context, _at(100), 112);
    await tester.pumpAndSettle();
    expect(find.text('4日目'), findsOneWidget);
    expect(find.text('+12ページ'), findsOneWidget);
    expect(find.textContaining('残り266ページ\nこのペースなら'), findsOneWidget);

    await recordPage(context, _at(112), 120);
    await tester.pumpAndSettle();
    expect(find.text('4日目'), findsNothing);
    expect(find.text('+8ページ · 今日 20ページ'), findsOneWidget);

    // a correction is nothing to praise
    await recordPage(context, _at(120), 118);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(repo.page, 118);
  });

  testWidgets('one not saved is said to be so', (tester) async {
    final context = await pump(tester);
    repo.fails = true;
    await recordPage(context, _at(100), 112);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(ReadingMoment), findsNothing);
  });

  testWidgets('recorded from the days, they close and it is told below',
      (tester) async {
    await pumpAt(tester, StreakCard(books: [_at(100)]), width: 360, scale: 1);
    await tester.tap(find.byType(StreakCard));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('今日のページを記録'));
    await tester.tap(find.text('今日のページを記録'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '130');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(StreakSheet), findsNothing);
    expect(find.text('+30ページ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
