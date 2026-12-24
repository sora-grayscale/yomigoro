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

extension SortStateFilters on SortState {
  /// Whether some books of the list may be hidden
  bool get hasFilters =>
      onlyFavourite ||
      (years?.isNotEmpty ?? false) ||
      (tags?.isNotEmpty ?? false) ||
      bookType != null ||
      category != null;
}

/// The sorting and filters of the list of books of [status]
Bloc<SortEvent, SortState> sortBlocOf(
  BuildContext context,
  BookStatus status, {
  bool listen = false,
}) {
  switch (status) {
    case BookStatus.read:
      return listen
          ? context.watch<SortFinishedBooksBloc>()
          : context.read<SortFinishedBooksBloc>();
    case BookStatus.inProgress:
      return listen
          ? context.watch<SortInProgressBooksBloc>()
          : context.read<SortInProgressBooksBloc>();
    case BookStatus.forLater:
      return listen
          ? context.watch<SortForLaterBooksBloc>()
          : context.read<SortForLaterBooksBloc>();
    default:
      return listen
          ? context.watch<SortUnfinishedBooksBloc>()
          : context.read<SortUnfinishedBooksBloc>();
  }
}

/// Shows all the books of the list again; the sorting stays
void clearFilters(Bloc<SortEvent, SortState> bloc) {
  bloc
    ..add(const ChangeOnlyFavouriteEvent(false))
    ..add(const ChangeYearsEvent(null))
    ..add(const ChangeTagsEvent(null))
    ..add(const ChangeBookTypeEvent(null))
    ..add(const ChangeCategoryEvent(null));
}

/// A list whose books are all hidden by its filters
class NoBooksMatchFilters extends StatelessWidget {
  const NoBooksMatchFilters({super.key, required this.status});

  final BookStatus status;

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
              onPressed: () => clearFilters(sortBlocOf(context, status)),
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: Text(LocaleKeys.clear_filters.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
