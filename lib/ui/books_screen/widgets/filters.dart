import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_event.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_in_progress_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_unfinished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_wanted_books_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';

extension SortStateFilters on SortState {
  /// Whether some books of the list may be hidden
  bool get hasFilters =>
      onlyFavourite ||
      (years?.isNotEmpty ?? false) ||
      (tags?.isNotEmpty ?? false) ||
      bookType != null;
}

/// The sorting and filters of the books of [tab]
Bloc<SortEvent, SortState> sortBlocOf(
  BuildContext context,
  ShelfTab tab, {
  bool listen = false,
}) {
  T of<T extends Bloc<SortEvent, SortState>>() =>
      listen ? context.watch<T>() : context.read<T>();
  switch (tab) {
    case ShelfTab.read:
      return of<SortFinishedBooksBloc>();
    case ShelfTab.inProgress:
      return of<SortInProgressBooksBloc>();
    case ShelfTab.forLater:
      return of<SortForLaterBooksBloc>();
    case ShelfTab.wanted:
      return of<SortWantedBooksBloc>();
    case ShelfTab.unfinished:
      return of<SortUnfinishedBooksBloc>();
  }
}

/// Shows all the books of the list again; the sorting stays
void clearFilters(Bloc<SortEvent, SortState> bloc) {
  bloc
    ..add(const ChangeOnlyFavouriteEvent(false))
    ..add(const ChangeYearsEvent(null))
    ..add(const ChangeTagsEvent(null))
    ..add(const ChangeBookTypeEvent(null));
}

/// A list whose books are all hidden by its filters
class NoBooksMatchFilters extends StatelessWidget {
  const NoBooksMatchFilters({super.key, required this.tab});

  final ShelfTab tab;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              LocaleKeys.no_books_match_filters.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: () {
                clearFilters(sortBlocOf(context, tab));
                context.read<DisplayCubit>().setCategory(null);
              },
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: Text(LocaleKeys.clear_filters.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
