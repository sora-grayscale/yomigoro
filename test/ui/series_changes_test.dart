import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/repository.dart';
import 'package:openreads/ui/series_screen/series_name_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

class _Repo extends Fake implements Repository {
  int saves = 0;
  int fullReads = 0;
  int statusReads = 0;
  List<Book> saved = [];
  @override
  Future<List<Book>> getBooks(int status) async {
    statusReads++;
    return saved.where((e) => e.status.index == status).toList();
  }

  @override
  Future<List<Book>> getAllNotDeletedBooks() async {
    fullReads++;
    return saved;
  }

  @override
  Future<void> updateSeries(List<Book> books,
      {required bool alignAuthors}) async {
    expect(alignAuthors, false);
    saves++;
    saved = books;
  }
}

void main() {
  setUpAll(setUpUi);
  test('200 volumes are saved together with one shelf refresh', () async {
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final repo = _Repo();
    final cubit = BookCubit(repository: repo);
    addTearDown(cubit.close);
    await cubit.allBooks.first;
    final full = repo.fullReads;
    final statuses = repo.statusReads;
    final books = [
      for (int i = 1; i <= 200; i++)
        Book(
            id: i,
            title: '第$i巻',
            author: '著者',
            seriesName: 'シリーズ',
            status: BookStatus.forLater,
            readings: [],
            dateAdded: DateTime(2025),
            dateModified: DateTime(2026))
    ];
    await cubit.updateSeries([], alignAuthors: false);
    await cubit.updateSeries(books, alignAuthors: false);
    expect(repo.saves, 1);
    expect(repo.fullReads - full, 1);
    expect(repo.statusReads - statuses, 4);
    expect(cubit.allBooksNow, hasLength(200));
    expect((await cubit.toReadBooks.first), hasLength(200));
  });
  testWidgets('series dialog shows affected count and accepts a trimmed name',
      (tester) async {
    String? saved;
    await pumpAt(
        tester,
        Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  saved = await showDialog<String>(
                      context: context,
                      builder: (_) => const SeriesNameDialog(
                          count: 200,
                          title: 'シリーズ名を変更',
                          initialName: '旧',
                          suggestions: []));
                },
                child: const Text('open'))),
        width: 320,
        height: 540,
        scale: 2);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('200冊'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' 新しい名前 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved, '新しい名前');
  });
}
