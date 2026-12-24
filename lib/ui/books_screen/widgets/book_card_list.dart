import 'package:diacritic/diacritic.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/book_screen/widgets/page_dialog.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';

class BookCardList extends StatelessWidget {
  const BookCardList({
    super.key,
    required this.book,
    this.showProgress = true,
    required this.onPressed,
    required this.heroTag,
    required this.addBottomPadding,
    this.onLongPressed,
    this.cardColor,
    this.selectedTag,
  });

  final Book book;
  final bool showProgress;
  final String heroTag;
  final bool addBottomPadding;
  final Function() onPressed;
  final Function()? onLongPressed;
  final Color? cardColor;
  final String? selectedTag;

  /// What the books are sorted by, in a word or two
  SortType? _sortType(BuildContext context) =>
      context.select((DisplayCubit cubit) => cubit.state.sortAttributesOnList)
          ? sortBlocOf(context, ShelfTab.of(book), listen: true).state.sortType
          : null;

  String? _sortAttribute(SortType? sortedBy) {
    String day(DateTime date) {
      final locale = dateFormat.locale;
      return (date.year == DateTime.now().year
              ? DateFormat.MMMd(locale)
              : DateFormat.yMMMd(locale))
          .format(date);
    }

    switch (sortedBy) {
      case SortType.byPages:
        return book.pages == null
            ? null
            : LocaleKeys.pages_short.tr(args: ['${book.pages}']);
      case SortType.byStartDate:
        final date = getLatestStartDate(book);
        return date == null ? null : LocaleKeys.date_from.tr(args: [day(date)]);
      case SortType.byFinishDate:
        final date = getLatestFinishDate(book);
        return date == null ? null : day(date);
      case SortType.byDateAdded:
        return LocaleKeys.date_added_on.tr(args: [day(book.dateAdded)]);
      case SortType.byDateModified:
        return LocaleKeys.date_modified_on.tr(args: [day(book.dateModified)]);
      case SortType.byPublicationYear:
        return book.publicationYear == null
            ? null
            : LocaleKeys.published_in.tr(args: ['${book.publicationYear}']);
      case SortType.byPublisher:
        return book.publisher;
      default:
        return null;
    }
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
      if (page != null && context.mounted) {
        await recordPage(context, book, page);
      }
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
    return Padding(
      padding: EdgeInsets.only(bottom: addBottomPadding ? 90 : 0),
      child: Material(
        color: cardColor ?? Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          onLongPress: onLongPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Row(
              children: [
                SizedBox(
                  width: 60,
                  height: 90,
                  child: ExcludeSemantics(
                    child: BookCover(
                      book: book,
                      heroTag: heroTag,
                      withAuthor: false,
                      cacheWidth:
                          (90 * MediaQuery.devicePixelRatioOf(context)).ceil(),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(child: _buildDetails(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(BuildContext context) {
    final style = DiaryText(context);
    final rating = book.status == BookStatus.read ? book.rating : null;
    final sortedBy = _sortType(context);
    // the pages read say more than the day it was begun
    final attribute = showProgress &&
            book.status == BookStatus.inProgress &&
            sortedBy == SortType.byStartDate
        ? null
        : _sortAttribute(sortedBy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                book.title,
                // the volume at the end of long titles stays seen
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: style.title,
              ),
            ),
            if (book.favourite) _mark(context, Icons.favorite_rounded),
            if (book.pinned) _mark(context, Icons.push_pin),
            _buildBookFormatIcon(context),
          ],
        ),
        if (book.subtitle?.isNotEmpty == true)
          Text(
            book.subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.meta,
          ),
        if (book.author.isNotEmpty)
          Text(
            book.author,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style.meta,
          ),
        if (showProgress) _buildProgress(context),
        if (rating != null || attribute != null) ...[
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              if (rating != null)
                TextSpan(text: diaryRatingText(rating), style: style.accent),
              if (rating != null && attribute != null)
                const TextSpan(text: ' · '),
              if (attribute != null) TextSpan(text: attribute),
            ]),
            style: style.meta,
          ),
        ],
        _buildTags(context),
      ],
    );
  }

  Widget _mark(BuildContext context, IconData icon) => Padding(
        padding: const EdgeInsets.only(left: 8, top: 3),
        child:
            Icon(icon, size: 15, color: Theme.of(context).colorScheme.primary),
      );

  // paper is what most books are, and isn't told
  Widget _buildBookFormatIcon(BuildContext context) {
    final shown =
        context.select((DisplayCubit cubit) => cubit.state.bookFormatOnList);
    if (shown && book.bookFormat == BookFormat.audiobook) {
      return _mark(context, Icons.headphones_rounded);
    }
    if (shown && book.bookFormat == BookFormat.ebook) {
      return _mark(context, Icons.tablet_android_rounded);
    }
    return const SizedBox.shrink();
  }
}
