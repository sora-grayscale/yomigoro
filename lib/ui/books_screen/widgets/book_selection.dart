import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';

/// The books [book] stands for in a list: the volumes of its series, or
/// itself
Iterable<int> _idsOf(Book book, SeriesGroup? series) =>
    (series?.books ?? [book]).map((e) => e.id).whereType<int>();

/// Whether the book is chosen, or all of the volumes when it's a series
bool isBookSelected(List<int> selected, Book book, SeriesGroup? series) {
  if (selected.isEmpty) return false;
  final ids = _idsOf(book, series);
  return ids.isNotEmpty && ids.every(selected.contains);
}

/// Chooses the book or lets go of it, a series with all of its volumes
void toggleBookSelected(
    SelectedBooksCubit cubit, Book book, SeriesGroup? series) {
  final chosen = isBookSelected(cubit.state, book, series);
  for (final id in _idsOf(book, series).toList()) {
    if (cubit.state.contains(id) == chosen) cubit.onBookPressed(id);
  }
}
