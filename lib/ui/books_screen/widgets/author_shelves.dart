import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/books_screen/widgets/book_selection.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/series_screen/series_screen.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';

/// The books of a list as a shelf for each author: the covers side by side
/// under the name, which opens all there is of the author
class AuthorShelves extends StatefulWidget {
  const AuthorShelves({
    super.key,
    required this.shelves,
    required this.seriesGroups,
    required this.status,
    this.top,
    this.header,
    this.footer,
    this.enableSelection = true,
  });

  final List<AuthorShelf> shelves;

  /// The series of the books that stand for one, by book id
  final Map<int, SeriesGroup> seriesGroups;
  final BookStatus status;

  /// Above the shelves
  final Widget? top;

  /// A sliver under [top]
  final Widget? header;

  /// A sliver under the shelves
  final Widget? footer;

  /// Whether a long press chooses a book
  final bool enableSelection;

  @override
  State<AuthorShelves> createState() => _AuthorShelvesState();
}

class _AuthorShelvesState extends State<AuthorShelves>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const _coverWidth = 72.0;

  void _open(Book book) {
    final group = widget.seriesGroups[book.id];
    final selecting = context.read<SelectedBooksCubit>().state.isNotEmpty;
    if (book.id == null) return;
    if (selecting) return _select(book);
    if (group == null) context.read<CurrentBookCubit>().setBook(book);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => group == null
            ? BookScreen(heroTag: _heroTag(book))
            : SeriesScreen(
                seriesKey: group.key,
                title: group.title,
                status: widget.status,
              ),
      ),
    );
  }

  void _select(Book book) {
    if (book.id == null) return;
    toggleBookSelected(
        context.read<SelectedBooksCubit>(), book, widget.seriesGroups[book.id]);
  }

  String _heroTag(Book book) =>
      'author_${widget.enableSelection ? widget.status.name : 'wanted'}_${book.id}';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final selected = context.watch<SelectedBooksCubit>().state;
    return CustomScrollView(slivers: [
      if (widget.top != null) SliverToBoxAdapter(child: widget.top),
      if (widget.header != null) widget.header!,
      SliverPadding(
        padding: EdgeInsets.only(bottom: widget.footer == null ? 90 : 0),
        sliver: SliverList.builder(
          itemCount: widget.shelves.length,
          itemBuilder: (context, i) => _shelf(widget.shelves[i], selected),
        ),
      ),
      if (widget.footer != null) widget.footer!,
    ]);
  }

  Widget _shelf(AuthorShelf shelf, List<int> selected) {
    final text = DiaryText(context);
    final count = shelf.books.fold<int>(0,
        (sum, book) => sum + (widget.seriesGroups[book.id]?.books.length ?? 1));
    final named = shelf.name.isNotEmpty;
    if (shelf.books.length == 1 && named) {
      return _alone(shelf.name, shelf.books.single, count, selected);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: named ? () => _openAuthor(shelf.name) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
              child: Row(children: [
                Flexible(
                  child: Text(
                    named ? shelf.name : LocaleKeys.no_author.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.title,
                  ),
                ),
                const SizedBox(width: 8),
                Text(LocaleKeys.books_count.tr(args: ['$count']),
                    style: text.meta),
                if (named)
                  Icon(Icons.chevron_right_rounded,
                      size: 20, color: text.colors.onSurfaceVariant),
              ]),
            ),
          ),
        ),
        SizedBox(
          height: _coverWidth * 1.5,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: shelf.books.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _cover(shelf.books[i], selected),
          ),
        ),
      ]),
    );
  }

  void _openAuthor(String name) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SimiliarBooksScreen(author: name)),
      );

  // most authors have one book: its title is beside the cover, and no more
  // height is taken than by the cover
  Widget _alone(String author, Book book, int count, List<int> selected) {
    final text = DiaryText(context);
    final volumes = widget.seriesGroups[book.id] != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
      child: Row(children: [
        _cover(book, selected, width: 56),
        const SizedBox(width: 8),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openAuthor(author),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(children: [
                    Flexible(
                      child: Text(author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.title),
                    ),
                    Icon(Icons.chevron_right_rounded,
                        size: 20, color: text.colors.onSurfaceVariant),
                  ]),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _open(book),
              onLongPress: widget.enableSelection ? () => _select(book) : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Text(
                    volumes
                        ? '${book.title} · '
                            '${LocaleKeys.books_count.tr(args: ['$count'])}'
                        : book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _cover(Book book, List<int> selected, {double width = _coverWidth}) {
    final colors = Theme.of(context).colorScheme;
    final chosen = isBookSelected(selected, book, widget.seriesGroups[book.id]);
    final volumes = widget.seriesGroups[book.id]?.books.length;
    final cover = Stack(fit: StackFit.expand, children: [
      BookCover(
        book: book,
        heroTag: _heroTag(book),
        marks: volumes == null ? 0 : 1,
        withAuthor: false,
        cacheWidth: 216,
      ),
      if (volumes != null)
        Positioned(
          top: 4,
          right: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$volumes',
              textScaler:
                  MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.onPrimary,
              ),
            ),
          ),
        ),
      if (chosen)
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.35),
            border: Border.all(color: colors.primary, width: 3),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ]);
    return SizedBox(
      width: width,
      height: width * 1.5,
      child: Semantics(
        button: true,
        selected: chosen,
        label: BookCover.label(book),
        excludeSemantics: true,
        onTap: () => _open(book),
        onLongPress: widget.enableSelection ? () => _select(book) : null,
        child: GestureDetector(
          onTap: () => _open(book),
          onLongPress: widget.enableSelection ? () => _select(book) : null,
          child: cover,
        ),
      ),
    );
  }
}
