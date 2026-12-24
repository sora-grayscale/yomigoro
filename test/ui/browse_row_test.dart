import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_event.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/author_shelves.dart';
import 'package:openreads/ui/books_screen/widgets/browse_row.dart';

import 'harness.dart';

Book _book(int id, String title, String author) => Book(
      id: id,
      title: title,
      author: author,
      status: BookStatus.read,
      readings: const [],
      dateAdded: DateTime(2026),
      dateModified: DateTime(2026),
    );

void main() {
  setUpAll(setUpUi);
  setUp(() => HydratedBloc.storage = MemoryStorage());

  forEachSize('the order, the authors and how many',
      (tester, width, scale) async {
    final bloc = SortFinishedBooksBloc();
    Widget row(int shown) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: bloc),
            BlocProvider(create: (_) => DisplayCubit()),
          ],
          child: Scaffold(
              body:
                  BrowseRow(status: BookStatus.read, shown: shown, all: 1234)),
        );
    await pumpAt(tester, row(1234), width: width, scale: scale);
    expect(find.text('1234冊'), findsOneWidget);
    Badge dot() => tester.widget<Badge>(find.byType(Badge));
    expect(dot().isLabelVisible, isFalse);

    await tester.tap(find.text('著者別'));
    await tester.pumpAndSettle();
    expect(bloc.state.grouping, BookGrouping.author);
    await tester.tap(find.text('著者別'));
    await tester.pumpAndSettle();
    expect(bloc.state.grouping, BookGrouping.series);

    // filters are told by a dot, and in words
    bloc.add(const ChangeOnlyFavouriteEvent(true));
    await pumpAt(tester, row(12), width: width, scale: scale);
    await tester.pumpAndSettle();
    expect(dot().isLabelVisible, isTrue);
    expect(find.text('12 / 1234冊'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  forEachSize('a shelf for each author', (tester, width, scale) async {
    final volumes = [
      for (var i = 1; i < 4; i++) _book(i, '鋼の錬金術師 $i', '荒川弘'),
    ];
    final groups = <int, SeriesGroup>{};
    final hagane = groupSeries(volumes, groups);
    final gin = _book(5, '銀の匙', '荒川 弘 著');
    final selected = SelectedBooksCubit();
    await pumpAt(
      tester,
      BlocProvider.value(
        value: selected,
        child: Scaffold(
          body: AuthorShelves(
            shelves: [
              AuthorShelf('荒川弘', [...hagane, gin]),
              AuthorShelf('とても長い名前のガブリエル・ガルシア゠マルケス', [_book(6, '百年の孤独', '')]),
              AuthorShelf('', [_book(7, '広辞苑', '')]),
            ],
            seriesGroups: groups,
            status: BookStatus.read,
          ),
        ),
      ),
      width: width,
      scale: scale,
    );
    // the volumes are counted, and shown as one
    expect(find.text('荒川弘'), findsOneWidget);
    expect(find.text('4冊'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // books are chosen, a series isn't
    await tester.longPress(find.bySemanticsLabel('鋼の錬金術師 3、荒川弘'));
    expect(selected.state, isEmpty);
    await tester.longPress(find.bySemanticsLabel('銀の匙、荒川 弘 著'));
    await tester.pump();
    expect(selected.state, [5]);
    await tester.scrollUntilVisible(find.text('著者なし'), 100,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });
}
