import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:openreads/ui/common/rating_stars.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/rating_type_bloc/rating_type_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';

class BookCardListCompact extends StatelessWidget {
  const BookCardListCompact({
    super.key,
    required this.book,
    this.showProgress = true,
    required this.onPressed,
    required this.heroTag,
    required this.addBottomPadding,
    this.onLongPressed,
    this.cardColor,
  });

  final Book book;
  final bool showProgress;
  final String heroTag;
  final bool addBottomPadding;
  final Function() onPressed;
  final Function()? onLongPressed;
  final Color? cardColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(5, 0, 5, addBottomPadding ? 90 : 5),
      child: Card.filled(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        color: cardColor ?? Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          onLongPress: onLongPressed,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 60,
                  height: 60 * 1.5,
                  child: ExcludeSemantics(
                    child: BookCover(
                      book: book,
                      heroTag: heroTag,
                      cacheWidth:
                          (90 * MediaQuery.devicePixelRatioOf(context)).ceil(),
                    ),
                  ),
                ),
                const SizedBox(width: 15),
                _buildDetails(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Expanded _buildDetails(BuildContext context) {
    final progress = readingProgress(book);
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
                  overflow: TextOverflow.clip,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              book.favourite
                  ? Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 14,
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
                  style: TextStyle(
                    fontSize: 12,
                    color:
                        Theme.of(context).colorScheme.onSurface.withAlpha(180),
                  ),
                )
              : const SizedBox(),
          Text(
            book.author,
            softWrap: true,
            overflow: TextOverflow.clip,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.8),
            ),
          ),
          if (showProgress &&
              book.status == BookStatus.inProgress &&
              book.currentPage != null)
            if (progress != null)
              Row(children: [
                Expanded(
                    child: LinearProgressIndicator(
                        value: progress,
                        borderRadius: BorderRadius.circular(6),
                        semanticsLabel: LocaleKeys.reading_progress.tr())),
                const SizedBox(width: 8),
                Text('${(progress * 100).round()}%',
                    style: Theme.of(context).textTheme.labelSmall),
              ])
            else
              Text(LocaleKeys.page_at.tr(args: ['${book.currentPage}']),
                  style: Theme.of(context).textTheme.bodySmall),
          (book.publisher != null || book.publicationYear != null)
              ? Text(
                  '${book.publisher ?? ''}${book.publisher != null && book.publicationYear != null ? ', ' : ''}${book.publicationYear ?? ''}',
                  softWrap: true,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                    letterSpacing: 0.05,
                  ),
                )
              : const SizedBox(),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              book.status == BookStatus.read
                  ? _buildRating(context)
                  : const SizedBox(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBookFormatIcon(BuildContext context) {
    return BlocBuilder<DisplayCubit, DisplayState>(builder: (context, state) {
      if (!state.bookFormatOnList) return const SizedBox();

      return Icon(
        book.bookFormat == BookFormat.audiobook
            ? Icons.headphones_rounded
            : book.bookFormat == BookFormat.ebook
                ? Icons.tablet_android_rounded
                : Icons.menu_book_rounded,
        size: 14,
        color: Theme.of(context).colorScheme.primary,
      );
    });
  }

  Widget _buildRating(BuildContext context) {
    return BlocBuilder<RatingTypeBloc, RatingTypeState>(
      builder: (context, state) {
        if (state is RatingTypeBar) {
          return RatingBar(
            initialRating: (book.rating == null) ? 0 : (book.rating! / 10),
            allowHalfRating: true,
            glow: false,
            glowRadius: 1,
            itemSize: 16,
            ignoreGestures: true,
            itemPadding: const EdgeInsets.only(right: 3),
            ratingWidget: ratingStars(context),
            onRatingUpdate: (_) {},
          );
        } else {
          return Row(
            children: [
              Text(
                (book.rating == null) ? '0' : '${(book.rating! / 10)}',
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.star_rounded,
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
