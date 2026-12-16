import 'dart:io';
import 'package:diacritic/diacritic.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/rating_type_bloc/rating_type_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_in_progress_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_unfinished_books_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/book_screen/widgets/page_dialog.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';

class BookCardList extends StatelessWidget {
  const BookCardList({
    super.key,
    required this.book,
    required this.onPressed,
    required this.heroTag,
    required this.addBottomPadding,
    this.onLongPressed,
    this.cardColor,
    this.selectedTag,
  });

  final Book book;
  final String heroTag;
  final bool addBottomPadding;
  final Function() onPressed;
  final Function()? onLongPressed;
  final Color? cardColor;
  final String? selectedTag;

  Widget _buildSortAttribute() {
    return BlocBuilder<DisplayCubit, DisplayState>(
      builder: (context, state) {
        if (!state.sortAttributesOnList) return const SizedBox();

        switch (book.status) {
          case BookStatus.read:
            return BlocBuilder<SortFinishedBooksBloc, SortState>(
              builder: (_, state) => _buildSortAttributeContent(state.sortType),
            );
          case BookStatus.inProgress:
            return BlocBuilder<SortInProgressBooksBloc, SortState>(
              builder: (_, state) => _buildSortAttributeContent(state.sortType),
            );
          case BookStatus.forLater:
            return BlocBuilder<SortForLaterBooksBloc, SortState>(
              builder: (_, state) => _buildSortAttributeContent(state.sortType),
            );
          case BookStatus.unfinished:
            return BlocBuilder<SortUnfinishedBooksBloc, SortState>(
              builder: (_, state) => _buildSortAttributeContent(state.sortType),
            );
        }
      },
    );
  }

  Widget _buildSortAttributeContent(SortType sortType) {
    if (sortType == SortType.byPages) {
      return (book.pages != null) ? _buildPagesAttribute() : const SizedBox();
    } else if (sortType == SortType.byStartDate) {
      final latestStartDate = getLatestStartDate(book);

      return (latestStartDate != null)
          ? _buildDateAttribute(
              latestStartDate,
              LocaleKeys.started_on_date.tr(),
              false,
            )
          : const SizedBox();
    } else if (sortType == SortType.byFinishDate) {
      final latestFinishDate = getLatestFinishDate(book);

      return (latestFinishDate != null)
          ? _buildDateAttribute(
              latestFinishDate,
              LocaleKeys.finished_on_date.tr(),
              false,
            )
          : const SizedBox();
    } else if (sortType == SortType.byDateAdded) {
      return _buildDateAttribute(
        book.dateAdded,
        LocaleKeys.added_on.tr(),
        true,
      );
    } else if (sortType == SortType.byDateModified) {
      return _buildDateAttribute(
        book.dateModified,
        LocaleKeys.modified_on.tr(),
        true,
      );
    } else if (sortType == SortType.byPublicationYear) {
      return (book.publicationYear != null)
          ? _buildPublicationYearAttribute()
          : const SizedBox();
    }

    return const SizedBox();
  }

  // the page being read now
  Widget _buildProgress(BuildContext context) {
    if (book.status != BookStatus.inProgress) return const SizedBox();
    final total = (book.pages ?? 0) > 0 ? book.pages : null;
    final current = book.currentPage ?? 0;
    final pageNow = total == null ? current : current.clamp(0, total).toInt();
    final progress = readingProgress(book);

    // the page is updated from the list, without opening the book; when
    // books are being selected, a tap selects
    Future<void> enterPage() async {
      if (context.read<SelectedBooksCubit>().state.isNotEmpty) {
        onPressed();
        return;
      }
      final page = await askPage(
        context,
        title: LocaleKeys.page_now.tr(),
        current: pageNow,
        total: total,
      );
      if (page != null) await ReadingLog.savePage(book, page);
    }

    // A first entry and books without a page count need the same shortcut.
    final label = book.currentPage == null
        ? LocaleKeys.page_now.tr()
        : total == null
            ? LocaleKeys.page_at.tr(args: ['$pageNow'])
            : LocaleKeys.page_of.tr(args: ['$pageNow', '$total']);
    final edit = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, style: const TextStyle(fontSize: 12))),
        const SizedBox(width: 4),
        Icon(Icons.edit_outlined,
            size: 14, color: Theme.of(context).colorScheme.primary),
      ],
    );
    final bar = progress == null
        ? null
        : LinearProgressIndicator(
            value: progress,
            borderRadius: BorderRadius.circular(2),
          );
    return Semantics(
      button: true,
      child: InkWell(
        onTap: enterPage,
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: bar == null
              ? Align(alignment: AlignmentDirectional.centerStart, child: edit)
              : MediaQuery.textScalerOf(context).scale(12) > 18
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [edit, const SizedBox(height: 4), bar],
                    )
                  : Row(children: [
                      Expanded(child: bar),
                      const SizedBox(width: 8),
                      Flexible(flex: 2, child: edit),
                    ]),
        ),
      ),
    );
  }

  Text _buildPagesAttribute() =>
      Text('${book.pages} ${LocaleKeys.pages_lowercase.tr()}');

  Column _buildPublicationYearAttribute() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          LocaleKeys.enter_publication_year.tr(),
          style: const TextStyle(fontSize: 12),
        ),
        Text(
          book.publicationYear.toString(),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Column _buildDateAttribute(
    DateTime date,
    String label,
    bool includeTime,
  ) {
    const timeTextStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.bold,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12),
        ),
        includeTime
            ? Text(
                '${dateFormat.format(date)} ${date.hour}:${date.minute.toString().padLeft(2, '0')}',
                style: timeTextStyle,
              )
            : Text(
                dateFormat.format(date),
                style: timeTextStyle,
              ),
      ],
    );
  }

  Widget _buildTags(BuildContext context) {
    return BlocBuilder<DisplayCubit, DisplayState>(
      builder: (_, state) {
        switch (book.status) {
          case BookStatus.read:
            return _buildTagsContent(state.tagsOnList, context);
          case BookStatus.inProgress:
            return _buildTagsContent(state.tagsOnList, context);
          case BookStatus.forLater:
            return _buildTagsContent(state.tagsOnList, context);
          case BookStatus.unfinished:
            return _buildTagsContent(state.tagsOnList, context);
        }
      },
    );
  }

  Widget _buildTagsContent(bool displayTags, BuildContext context) {
    if (displayTags) {
      return (book.tags == null)
          ? const SizedBox()
          : Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    children: _generateTagChips(context: context),
                  ),
                ),
              ],
            );
    }

    return const SizedBox();
  }

  Widget _buildTagChip({
    required String tag,
    required BuildContext context,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      // opens the books with the tag, it isn't a filter
      child: ActionChip(
        padding: const EdgeInsets.all(5),
        backgroundColor: tag == selectedTag
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
        label: Text(
          tag,
          style: const TextStyle(fontSize: 12),
        ),
        onPressed: () {
          if (tag == selectedTag) return;

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SimiliarBooksScreen(
                tag: tag,
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _generateTagChips({required BuildContext context}) {
    final chips = List<Widget>.empty(growable: true);

    if (book.tags == null) {
      return [];
    }

    final tags = book.tags!.split('|||||');

    tags.sort((a, b) => removeDiacritics(a.toLowerCase())
        .compareTo(removeDiacritics(b.toLowerCase())));

    for (var tag in tags) {
      chips.add(_buildTagChip(
        tag: tag,
        context: context,
      ));
    }

    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final coverFile = book.getCoverFile();

    return Padding(
      padding: EdgeInsets.fromLTRB(5, 0, 5, addBottomPadding ? 90 : 5),
      child: Card.filled(
        color: cardColor,
        child: InkWell(
          onTap: onPressed,
          onLongPress: onLongPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCover(coverFile),
                SizedBox(width: (coverFile != null) ? 15 : 0),
                _buildDetails(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Expanded _buildDetails(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  book.title,
                  softWrap: true,
                  // the volume at the end of long titles stays seen
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              book.favourite
                  ? Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: FaIcon(
                        FontAwesomeIcons.solidHeart,
                        size: 15,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    )
                  : const SizedBox(),
              const SizedBox(width: 10),
              if (book.pinned)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.push_pin,
                    size: 15,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              _buildBookFormatIcon(context),
            ],
          ),
          book.subtitle != null && book.subtitle!.isNotEmpty
              ? Text(
                  book.subtitle!,
                  softWrap: true,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                )
              : const SizedBox(),
          Text(
            book.author,
            softWrap: true,
            overflow: TextOverflow.clip,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          (book.publisher != null || book.publicationYear != null)
              ? Text(
                  '${book.publisher ?? ''}${book.publisher != null && book.publicationYear != null ? ', ' : ''}${book.publicationYear ?? ''}',
                  softWrap: true,
                  overflow: TextOverflow.clip,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                )
              : const SizedBox(),
          _buildProgress(context),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              book.status == BookStatus.read
                  ? _buildRating(context)
                  : const SizedBox(),
              _buildSortAttribute(),
            ],
          ),
          _buildTags(context),
        ],
      ),
    );
  }

  Widget _buildBookFormatIcon(BuildContext context) {
    return BlocBuilder<DisplayCubit, DisplayState>(builder: (context, state) {
      if (!state.bookFormatOnList) return const SizedBox();

      return FaIcon(
        book.bookFormat == BookFormat.audiobook
            ? FontAwesomeIcons.headphones
            : book.bookFormat == BookFormat.ebook
                ? FontAwesomeIcons.tabletScreenButton
                : FontAwesomeIcons.bookOpen,
        size: 15,
        color: Theme.of(context).colorScheme.primary,
      );
    });
  }

  SizedBox _buildCover(File? coverFile) {
    const coverWidth = 85.0;
    const coverHeight = coverWidth * 1.5;

    return SizedBox(
      width: (coverFile != null) ? coverWidth : 0,
      height: coverHeight,
      child: (coverFile != null)
          ? Hero(
              tag: heroTag,
              transitionOnUserGestures: true,
              flightShuttleBuilder: buildCoverHeroFlight,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.file(
                  coverFile,
                  width: coverWidth,
                  height: coverHeight,
                  fit: BoxFit.cover,
                  frameBuilder: (
                    BuildContext context,
                    Widget child,
                    int? frame,
                    bool wasSynchronouslyLoaded,
                  ) {
                    if (wasSynchronouslyLoaded) {
                      return child;
                    }
                    return AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      child: child,
                    );
                  },
                ),
              ),
            )
          : const SizedBox(),
    );
  }

  Widget _buildRating(BuildContext context) {
    return BlocBuilder<RatingTypeBloc, RatingTypeState>(
      builder: (context, state) {
        if (state is RatingTypeBar) {
          return RatingBar.builder(
            initialRating: (book.rating == null) ? 0 : (book.rating! / 10),
            allowHalfRating: true,
            unratedColor: Theme.of(context).colorScheme.surfaceContainerLow,
            glow: false,
            glowRadius: 1,
            itemSize: 18,
            ignoreGestures: true,
            itemPadding: const EdgeInsets.only(right: 3),
            itemBuilder: (context, _) => FaIcon(
              FontAwesomeIcons.solidStar,
              color: Theme.of(context).colorScheme.primary,
            ),
            onRatingUpdate: (_) {},
          );
        } else {
          return Row(
            children: [
              Text(
                (book.rating == null) ? '0' : '${(book.rating! / 10)}',
              ),
              const SizedBox(width: 5),
              FaIcon(
                FontAwesomeIcons.solidStar,
                color: Theme.of(context).colorScheme.primary,
                size: 14,
              ),
            ],
          );
        }
      },
    );
  }
}
