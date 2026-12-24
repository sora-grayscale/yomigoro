import 'package:openreads/core/constants/enums/sort_type.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';

/// The order and filters of ほしい, apart from those of 積読
class SortWantedBooksBloc extends SortForLaterBooksBloc {
  SortWantedBooksBloc()
      : super(const SortState(
          sortType: SortType.byTitle,
          isAsc: true,
          onlyFavourite: false,
          filterTagsAsAnd: false,
        ));

  // kept by a name of its own, whatever the class is called
  @override
  String get storagePrefix => 'SortWantedBooksBloc';
}
