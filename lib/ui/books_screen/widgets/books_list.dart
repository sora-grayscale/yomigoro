import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/book_selection.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/series_screen/series_screen.dart';

class BooksList extends StatefulWidget {
  const BooksList({
    super.key,
    required this.books,
    required this.listNumber,
    this.allBooksCount,
    this.selectedTag,
    this.seriesGroups,
    this.seriesStatus,
    this.enableSelection = true,
    this.top,
    this.header,
  });

  /// A sliver above the books, e.g. what to read next
  final Widget? header;

  final List<Book> books;
  final int listNumber;
  final int? allBooksCount;
  final String? selectedTag;

  // the series of the books that stand for a series, by book id
  final Map<int, SeriesGroup>? seriesGroups;

  // the status of the books, the series screen lists only its volumes
  final BookStatus? seriesStatus;

  // multi-select by long-pressing a book
  final bool enableSelection;

  /// Above the books, in place of their number
  final Widget? top;

  @override
  State<BooksList> createState() => _BooksListState();
}

class _BooksListState extends State<BooksList>
    with AutomaticKeepAliveClientMixin {
  void onPressed(int index, bool multiSelectMode, String heroTag) {
    if (widget.books[index].id == null) return;
    if (multiSelectMode) return _toggle(index);
    if (_openSeries(index)) return;

    context.read<CurrentBookCubit>().setBook(widget.books[index]);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BookScreen(heroTag: heroTag),
      ),
    );
  }

  void onLongPressed(int index) {
    if (widget.books[index].id == null) return;
    if (!widget.enableSelection) return;

    _toggle(index);
  }

  SeriesGroup? _seriesOf(int index) =>
      widget.seriesGroups?[widget.books[index].id];

  void _toggle(int index) => toggleBookSelected(
      context.read<SelectedBooksCubit>(),
      widget.books[index],
      _seriesOf(index));

  bool _isSelected(int index, List<int> list) =>
      isBookSelected(list, widget.books[index], _seriesOf(index));

  // a series is shown as one of its volumes, which opens the series
  bool _openSeries(int index) {
    final group = _seriesOf(index);
    if (group == null) return false;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SeriesScreen(
          seriesKey: group.key,
          title: group.title,
          status: widget.seriesStatus,
        ),
      ),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return CustomScrollView(
      slivers: [
        if (widget.top != null)
          SliverToBoxAdapter(child: widget.top)
        else if (widget.allBooksCount != null)
          NumberOfBooks(count: widget.allBooksCount!),
        if (widget.header != null) widget.header!,
        BlocBuilder<SelectedBooksCubit, List<int>>(builder: (context, list) {
          return _buildList(list: list);
        }),
      ],
    );
  }

  @override
  bool get wantKeepAlive => true;

  Widget _buildList({
    required List<int> list,
  }) {
    bool multiSelectMode = list.isNotEmpty;

    return SliverList.builder(
      itemCount: widget.books.length,
      itemBuilder: (context, index) => _buildCard(index, multiSelectMode, list),
    );
  }

  Widget _buildCard(int index, bool multiSelectMode, List<int> list) {
    const unselectedCardColor = null;
    final selectedCardColor = Theme.of(context).colorScheme.secondaryContainer;

    return Builder(
      builder: (context) {
        final heroTag = 'tag_${widget.listNumber}_${widget.books[index].id}';
        Color? color =
            _isSelected(index, list) ? selectedCardColor : unselectedCardColor;
        return BlocBuilder<DisplayCubit, DisplayState>(
          builder: (context, state) {
            if (state.type == DisplayType.compactList) {
              return BookCardListCompact(
                book: widget.books[index],
                showProgress:
                    widget.seriesGroups?[widget.books[index].id] == null,
                heroTag: heroTag,
                cardColor: color,
                addBottomPadding: (widget.books.length == index + 1),
                onPressed: () => onPressed(index, multiSelectMode, heroTag),
                onLongPressed: () => onLongPressed(index),
              );
            } else if (state.type == DisplayType.list) {
              return BookCardList(
                book: widget.books[index],
                showProgress:
                    widget.seriesGroups?[widget.books[index].id] == null,
                heroTag: heroTag,
                cardColor: color,
                addBottomPadding: (widget.books.length == index + 1),
                onPressed: () => onPressed(index, multiSelectMode, heroTag),
                onLongPressed: () => onLongPressed(index),
                selectedTag: widget.selectedTag,
              );
            } else {
              return const SizedBox.shrink();
            }
          },
        );
      },
    );
  }
}
