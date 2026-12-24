import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/resources/repository.dart';
import 'package:openreads/ui/book_screen/widgets/finish_book_sheet.dart';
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

  @override
  Future<Book?> getBook(int id) async => book;

  Book book = _at(378);
  bool finishFails = false;

  @override
  Future<ReadingLogEntry?> logFinished(
          int bookId, int page, DateTime day) async =>
      null;

  int undoneLogs = 0;

  @override
  Future<void> restoreLogRow(
      int bookId, DateTime day, ReadingLogEntry? previous) async {
    undoneLogs++;
  }
}

class _Shelf extends Fake implements BookCubit {
  _Shelf(this.repo);

  final _Repo Function() repo;

  @override
  Repository get repository => repo();

  @override
  List<Book>? get allBooksNow => [repo().book];

  @override
  Future<void> updateBook(Book book,
      {Uint8List? cover, BuildContext? context}) async {
    if (repo().finishFails) throw StateError('full');
    repo().book = book;
  }

  @override
  Future<void> refreshReadingPage(int id) async {}
}

void main() {
  setUpAll(setUpUi);

  late _Repo repo;
  final now = DateTime.now();

  setUp(() async {
    bookCubit = _Shelf(() => repo);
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

  late CurrentBookCubit opened;

  Future<void> finish(WidgetTester tester) async {
    // the book is open too, over the shelf
    opened = CurrentBookCubit()..setBook(repo.book);
    addTearDown(opened.close);
    await tester.pumpWidget(BlocProvider.value(
      value: opened,
      child: testApp(const Text('ページ')),
    ));
    await tester.pumpAndSettle();
    final context = tester.element(find.text('ページ'));
    expect(await recordPage(context, _at(360), 378), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.text('読み終えた'));
    await tester.pumpAndSettle();
    expect(find.byType(FinishBookSheet), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(FinishBookSheet), matching: find.text('読み終えた')));
    await tester.pumpAndSettle();
  }

  testWidgets('on the last page the book is finished from here, and undone',
      (tester) async {
    await finish(tester);
    expect(repo.book.status, BookStatus.read);
    expect(opened.state.status, BookStatus.read);
    await tester.tap(find.text('元に戻す'));
    await tester.pumpAndSettle();
    expect(repo.book.status, BookStatus.inProgress);
    expect(repo.undoneLogs, 1);
    expect(opened.state.status, BookStatus.inProgress);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a finish not saved takes its log back', (tester) async {
    repo.finishFails = true;
    await finish(tester);
    expect(repo.book.status, BookStatus.inProgress);
    expect(repo.undoneLogs, 1);
    expect(find.byType(SnackBar), findsOneWidget);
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
