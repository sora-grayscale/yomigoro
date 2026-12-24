import 'dart:math';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/series_screen/series_screen.dart';

class BooksGrid extends StatefulWidget {
  const BooksGrid({
    super.key,
    required this.books,
    required this.listNumber,
    this.allBooksCount,
    required this.gridType,
    required this.gridSize,
    required this.titleOverCover,
    this.seriesGroups,
    this.seriesStatus,
    this.enableSelection = true,
    this.top,
    this.header,
    this.footer,
  });

  /// A sliver under the books
  final Widget? footer;

  /// A sliver above the books, e.g. what to read next
  final Widget? header;

  final List<Book> books;
  final int listNumber;
  final int? allBooksCount;
  final DisplayType gridType;
  final int gridSize;
  final bool titleOverCover;

  // the series of the books that stand for a series, by book id
  final Map<int, SeriesGroup>? seriesGroups;

  // the status of the books, the series screen lists only its volumes
  final BookStatus? seriesStatus;

  // multi-select by long-pressing a book
  final bool enableSelection;

  /// Above the books, in place of their number
  final Widget? top;

  /// Books across: no more than two with large text and titles under the
  /// covers, or only a character or two of them would be seen
  static int across(BuildContext context, int size,
          {required bool titlesUnder}) =>
      titlesUnder && MediaQuery.textScalerOf(context).scale(1) > 1.5
          ? min(size, 2)
          : size;

  @override
  State<BooksGrid> createState() => _BooksGridState();
}

class _BooksGridState extends State<BooksGrid>
    with AutomaticKeepAliveClientMixin {
  void _onPressed(int index, bool multiSelectMode, String heroTag) {
    if (widget.books[index].id == null) return;
    if (_openSeries(index, multiSelectMode)) return;

    if (multiSelectMode) {
      context.read<SelectedBooksCubit>().onBookPressed(widget.books[index].id!);
      return;
    }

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
    if (widget.seriesGroups?[widget.books[index].id] != null) return;

    context.read<SelectedBooksCubit>().onBookPressed(widget.books[index].id!);
  }

  // a series is shown as one of its volumes, which opens the series
  bool _openSeries(int index, bool multiSelectMode) {
    final group = widget.seriesGroups?[widget.books[index].id];
    if (group == null) return false;

    if (!multiSelectMode) {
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
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // not in the slivers: they are laid out at every step of a scroll
    return LayoutBuilder(
        builder: (context, box) => CustomScrollView(
              slivers: [
                if (widget.top != null)
                  SliverToBoxAdapter(child: widget.top)
                else if (widget.allBooksCount != null)
                  NumberOfBooks(count: widget.allBooksCount!),
                if (widget.header != null) widget.header!,
                BlocBuilder<SelectedBooksCubit, List<int>>(
                    builder: (context, list) {
                  return _buildGrid(list: list, extent: box.maxWidth - 16);
                }),
                if (widget.footer != null) widget.footer!,
              ],
            ));
  }

  @override
  bool get wantKeepAlive => true;

  Widget _buildGrid({
    required List<int> list,
    required double extent,
  }) {
    bool multiSelectMode = list.isNotEmpty;

    final across = BooksGrid.across(context, widget.gridSize,
        titlesUnder: widget.gridType == DisplayType.detailedGrid &&
            !widget.titleOverCover);
    final width = (extent - 4 * (across - 1)) / across;
    // half as much again, for covers wider than ours
    final cacheWidth =
        (width * 1.5 * MediaQuery.devicePixelRatioOf(context)).ceil();

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(8, 8, 8, widget.footer == null ? 90 : 8),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: across,
          mainAxisExtent: widget.gridType == DisplayType.detailedGrid
              ? BookCardGridDetailed.extent(context, width,
                  titleOverCover: widget.titleOverCover)
              : width * 1.5,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: widget.books.length,
        itemBuilder: (context, index) {
          final heroTag = 'tag_${widget.listNumber}_${widget.books[index].id}';
          Color borderColor =
              multiSelectMode && list.contains(widget.books[index].id)
                  ? Theme.of(context).colorScheme.secondary
                  : Colors.transparent;
          final double borderWidth =
              multiSelectMode && list.contains(widget.books[index].id)
                  ? 3.0
                  : 0.0;

          return Container(
              decoration: multiSelectMode
                  ? BoxDecoration(
                      border: Border.all(
                        color: borderColor,
                        width: borderWidth,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    )
                  : null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildCard(index, heroTag, multiSelectMode, cacheWidth),
                  _buildBadge(index),
                  _buildFormatBadge(index),
                  if (widget.books[index].pinned)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: IgnorePointer(
                        child: Icon(
                          Icons.push_pin,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                          shadows: const [
                            Shadow(blurRadius: 4, color: Colors.black54),
                          ],
                        ),
                      ),
                    ),
                  _buildMultiSelectOverlay(
                    multiSelectMode,
                    list,
                    index,
                    heroTag,
                  ),
                ],
              ));
        },
      ),
    );
  }

  // e-books and audiobooks, as the covers look the same as paper books
  Widget _buildFormatBadge(int index) {
    final format = widget.books[index].bookFormat;
    if (format != BookFormat.ebook && format != BookFormat.audiobook) {
      return const SizedBox();
    }

    return BlocBuilder<DisplayCubit, DisplayState>(
      builder: (context, state) {
        if (!state.bookFormatOnList) return const SizedBox();

        final colorScheme = Theme.of(context).colorScheme;
        return Positioned(
          left: 6,
          top: widget.books[index].pinned ? 27 : 6,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Icon(
                format == BookFormat.ebook
                    ? Icons.tablet_android_rounded
                    : Icons.headphones_rounded,
                semanticLabel: (format == BookFormat.ebook
                        ? LocaleKeys.ebook_badge
                        : LocaleKeys.audiobook_badge)
                    .tr(),
                size: 14,
                color: colorScheme.onTertiaryContainer,
              ),
            ),
          ),
        );
      },
    );
  }

  // A representative volume cannot describe the progress of a series.
  Widget _buildBadge(int index) {
    final group = widget.seriesGroups?[widget.books[index].id];
    final book = widget.books[index];
    final progress =
        book.status == BookStatus.inProgress ? readingProgress(book) : null;
    if (group == null && progress == null) return const SizedBox();

    final colorScheme = Theme.of(context).colorScheme;
    return Positioned(
      top: 6,
      right: 6,
      left: book.pinned ||
              book.bookFormat == BookFormat.ebook ||
              book.bookFormat == BookFormat.audiobook
          ? 26
          : 6,
      child: IgnorePointer(
        child: Align(
            alignment: Alignment.topRight,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    group != null
                        ? '${group.books.length}'
                        : '${(progress! * 100).round()}%',
                    // no larger than the room made for it over the title
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.3),
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ))),
      ),
    );
  }

  Widget _buildMultiSelectOverlay(
    bool multiSelectMode,
    List<int> list,
    int index,
    String heroTag,
  ) {
    if (!multiSelectMode || !list.contains(widget.books[index].id)) {
      return const SizedBox();
    }

    return InkWell(
      onTap: () => _onPressed(
        index,
        multiSelectMode,
        heroTag,
      ),
      onLongPress: () => onLongPressed(index),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 0.5, sigmaY: 0.5),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withAlpha(150),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(
      int index, String heroTag, bool multiSelectMode, int cacheWidth) {
    return BlocBuilder<DisplayCubit, DisplayState>(
      builder: (context, state) {
        final book = widget.books[index];
        // the pin, the format, the progress or the number of volumes
        final format = state.bookFormatOnList &&
            (book.bookFormat == BookFormat.ebook ||
                book.bookFormat == BookFormat.audiobook);
        final marked = book.pinned ||
            format ||
            widget.seriesGroups?[book.id] != null ||
            (book.status == BookStatus.inProgress &&
                readingProgress(book) != null);
        // the format is under the pin
        final marks = book.pinned && format
            ? 2
            : marked
                ? 1
                : 0;
        if (state.type == DisplayType.detailedGrid) {
          return BookCardGridDetailed(
            marks: marks,
            cacheWidth: cacheWidth,
            book: widget.books[index],
            heroTag: heroTag,
            addBottomPadding: (widget.books.length == index + 1),
            onPressed: () => _onPressed(
              index,
              multiSelectMode,
              heroTag,
            ),
            onLongPressed:
                widget.enableSelection ? () => onLongPressed(index) : null,
          );
        } else {
          return BookCardGrid(
            marks: marks,
            cacheWidth: cacheWidth,
            book: widget.books[index],
            heroTag: heroTag,
            addBottomPadding: (widget.books.length == index + 1),
            onPressed: () => _onPressed(
              index,
              multiSelectMode,
              heroTag,
            ),
            onLongPressed:
                widget.enableSelection ? () => onLongPressed(index) : null,
          );
        }
      },
    );
  }
}
