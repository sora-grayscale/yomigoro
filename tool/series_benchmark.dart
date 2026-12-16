// Run with flutter test --no-pub tool/series_benchmark.dart on Linux with SQLite.
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_merge.dart';
import 'package:openreads/database/database_controler.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'memory_controller.dart';

class _Repo extends Repository {
  _Repo(Database database) : _memory = MemoryController(database);
  final MemoryController _memory;
  @override
  DatabaseController get dbController => _memory;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test('series edit until all library streams are refreshed', () async {
    // Flutter test outside test/ so the SQLite benchmark runs only on request.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(
        {SharedPreferencesKeys.coverMigrationDone: true});
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    final repo = _Repo(db);
    final books = [
      for (int i = 1; i <= 100; i++)
        Book(
            id: i,
            title: '物語 $i',
            author: '山田',
            status: BookStatus.forLater,
            readings: [],
            dateAdded: DateTime(2025),
            dateModified: DateTime(2026))
    ];
    final columns = books.first.toJSON().keys.where((k) => k != 'id').join(',');
    await db
        .execute('CREATE TABLE booksTable (id INTEGER PRIMARY KEY, $columns)');
    await repo.dbController.createBooks(books);
    final cubit = BookCubit(repository: repo);
    addTearDown(cubit.close);
    final streams = [
      cubit.allBooks,
      cubit.finishedBooks,
      cubit.inProgressBooks,
      cubit.toReadBooks,
      cubit.unfinishedBooks
    ];
    await Future.wait(streams.map((s) => s.first));
    Future<int> measure(bool batch, int round) async {
      final count = batch ? 1 : books.length;
      final refreshed =
          Future.wait(streams.map((s) => s.skip(1).take(count).last));
      final name = 'シリーズ$round-$batch';
      final changed = groupedIntoSeries(name, books, now: DateTime.now());
      final timer = Stopwatch()..start();
      if (batch) {
        await cubit.updateSeries(changed, alignAuthors: false);
      } else {
        for (final book in changed) {
          await cubit.updateBook(book);
        }
      }
      await refreshed;
      timer.stop();
      expect(cubit.allBooksNow!.where((e) => e.seriesName == name),
          hasLength(books.length));
      return timer.elapsedMicroseconds;
    }

    final old = <int>[];
    final updated = <int>[];
    for (int i = 0; i < 6; i++) {
      final before = await measure(false, i);
      final after = await measure(true, i);
      if (i > 0) {
        old.add(before);
        updated.add(after);
      }
    }
    old.sort();
    updated.sort();
    debugPrint(
        '100 volumes, median of five in microseconds. Per book $old, batch $updated. Speedup ${old[2] / updated[2]}');
  });
}
