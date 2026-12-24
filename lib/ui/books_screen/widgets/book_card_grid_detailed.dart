import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/books_screen/widgets/grid_book_label.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

class BookCardGridDetailed extends StatelessWidget {
  const BookCardGridDetailed({
    super.key,
    required this.book,
    required this.onPressed,
    required this.heroTag,
    required this.addBottomPadding,
    this.onLongPressed,
    this.marks = 0,
    this.cacheWidth,
  });

  final Book book;
  final String heroTag;
  final bool addBottomPadding;
  final Function() onPressed;
  final Function()? onLongPressed;

  /// Rows of marks over the top of the cover
  final int marks;

  /// See [BookCover.cacheWidth]
  final int? cacheWidth;

  /// How high a cell [width] wide is: a cover of 2 by 3, and under it the
  /// title and author, whatever the size of the text
  static double extent(BuildContext context, double width,
      {required bool titleOverCover}) {
    final cover = (width - 6) * 1.5 + 6;
    if (titleOverCover) return cover;
    final style = DiaryText(context);
    double line(TextStyle? style) => (TextPainter(
          text: TextSpan(text: 'あ', style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout())
            .height;
    return (cover + 4 + line(style.caption) + line(style.meta)).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final overlay =
        context.select((DisplayCubit c) => c.state.showTitleOverCover);
    // a made cover says the title itself
    final made = book.getCoverFile() == null;
    final colors = Theme.of(context).colorScheme;
    final style = DiaryText(context);
    final radius = BorderRadius.circular(diaryCoverRadius);
    final cover = ClipRRect(
      borderRadius: radius,
      child: Stack(fit: StackFit.expand, children: [
        BookCover(
            book: book,
            heroTag: heroTag,
            marks: marks,
            cacheWidth: cacheWidth,
            withAuthor: overlay || !made),
        if (overlay && !made)
          Padding(
              padding: const EdgeInsets.fromLTRB(4, 28, 4, 4),
              child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh.withAlpha(242),
                        borderRadius: radius),
                    child: GridBookLabel(book: book, compact: true),
                  ))),
      ]),
    );
    return InkWell(
      borderRadius: radius,
      onTap: onPressed,
      onLongPress: onLongPressed,
      child: Padding(
          padding: const EdgeInsets.all(3),
          child: overlay
              ? made
                  ? Semantics(label: BookCover.label(book), child: cover)
                  : cover
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                        child: made
                            ? Semantics(
                                label: [
                                  book.title,
                                  if (book.subtitle?.isNotEmpty == true)
                                    book.subtitle!,
                                ].join('、'),
                                child: cover)
                            : cover),
                    const SizedBox(height: 4),
                    // the title is on a made cover, and isn't said twice
                    Text(made ? book.author : book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: made
                            ? style.caption?.copyWith(color: style.meta?.color)
                            : style.caption),
                    // the line is kept, for covers side by side to be alike
                    Text(made ? '' : book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.meta),
                  ],
                )),
    );
  }
}
