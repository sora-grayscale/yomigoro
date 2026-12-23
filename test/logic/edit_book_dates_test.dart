import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading.dart';

import '../ui/harness.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  group('a new book is read or being read from today', () {
    test('read: finished today, being read: started today', () {
      final cubit = EditBookCubit()..setTodayForNewBook();
      expect(cubit.state.readings.single.finishDate, today);
      expect(cubit.state.readings.single.startDate, null);

      cubit.setStatus(BookStatus.inProgress);
      expect(cubit.state.readings.single.startDate, today);
      expect(cubit.state.readings.single.finishDate, null);

      cubit.setStatus(BookStatus.forLater);
      expect(cubit.state.readings, isEmpty);
    });

    test('a wanted book has no dates', () {
      final cubit = EditBookCubit()..setTodayForNewBook();
      cubit.setWanted();
      expect(cubit.state.readings, isEmpty);
    });

    test('a date removed by hand does not come back', () {
      final cubit = EditBookCubit()..setTodayForNewBook();
      cubit.removeReading(0);
      cubit.setStatus(BookStatus.read);
      expect(cubit.state.readings, isEmpty);
    });

    test(
        'a duplicate gets no dates, and editing does not change the shown book',
        () {
      final shown = Book.empty(status: BookStatus.read)
        ..readings = [Reading(finishDate: DateTime(2020))];
      final cubit = EditBookCubit()
        ..setBook(shown.copyWith(id: 5))
        ..setTodayForNewBook(fill: false)
        ..setReadingFinishDate(DateTime(2021), 0);
      expect(cubit.state.readings.single.finishDate, DateTime(2021));
      expect(shown.readings.single.finishDate, DateTime(2020));
    });

    test('dates set by hand are kept', () {
      final cubit = EditBookCubit()
        ..setBook(Book.empty(status: BookStatus.forLater))
        ..addNewReading(Reading(finishDate: DateTime(2020, 5, 1)));

      cubit.setStatus(BookStatus.read);
      expect(cubit.state.readings.single.finishDate, DateTime(2020, 5, 1));
      cubit.setStatus(BookStatus.forLater);
      expect(cubit.state.readings, hasLength(1));
    });

    test('a book already saved keeps its readings', () {
      final cubit = EditBookCubit()
        ..setBook(Book.empty(status: BookStatus.forLater).copyWith(id: 3));

      cubit.setStatus(BookStatus.read);
      expect(cubit.state.readings, isEmpty);
    });
  });

  test('the bookshelf opens at the tab of before', () {
    HydratedBloc.storage = MemoryStorage();
    BooksTabIndexCubit().setTab(ShelfTab.wanted);
    expect(BooksTabIndexCubit().state, ShelfTab.wanted);
  });
}
