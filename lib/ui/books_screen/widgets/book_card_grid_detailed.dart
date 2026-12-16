import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/grid_book_label.dart';
import 'package:openreads/ui/books_screen/widgets/grid_cover.dart';

class BookCardGridDetailed extends StatelessWidget {
  const BookCardGridDetailed({
    super.key,
    required this.book,
    required this.onPressed,
    required this.heroTag,
    required this.addBottomPadding,
    this.onLongPressed,
  });

  final Book book;
  final String heroTag;
  final bool addBottomPadding;
  final Function() onPressed;
  final Function()? onLongPressed;

  @override
  Widget build(BuildContext context) {
    final overlay =
        context.select((DisplayCubit c) => c.state.showTitleOverCover);
    final file = book.getCoverFile();
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(8);
    final cover = ClipRRect(
      borderRadius: radius,
      child: Stack(fit: StackFit.expand, children: [
        if (file != null)
          GridCover(heroTag: heroTag, file: file)
        else
          ColoredBox(
              color: colors.primaryContainer.withAlpha(48),
              child: Align(
                  alignment: const Alignment(0, -0.45),
                  child: Icon(Icons.auto_stories_rounded,
                      color: colors.primary.withAlpha(110)))),
        if (overlay)
          Padding(
              padding: const EdgeInsets.fromLTRB(4, 28, 4, 4),
              child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh.withAlpha(242),
                        borderRadius: BorderRadius.circular(8)),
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
              ? cover
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: cover),
                    const SizedBox(height: 4),
                    Text(book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold)),
                    Text(book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, color: colors.onSurfaceVariant)),
                  ],
                )),
    );
  }
}
