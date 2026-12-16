import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/grid_book_label.dart';
import 'package:openreads/ui/books_screen/widgets/grid_cover.dart';

class BookCardGrid extends StatelessWidget {
  const BookCardGrid({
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
    final coverFile = book.getCoverFile();

    return Card.filled(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: onPressed,
        onLongPress: onLongPressed,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: coverFile != null
              ? GridCover(
                  heroTag: heroTag,
                  file: coverFile,
                )
              : _buildCardWithoutCover(
                  book: book,
                  context: context,
                ),
        ),
      ),
    );
  }

  Widget _buildCardWithoutCover({
    required Book book,
    required BuildContext context,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 28, 6, 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer.withAlpha(120),
        borderRadius: BorderRadius.circular(cornerRadius),
      ),
      alignment: Alignment.bottomLeft,
      child: GridBookLabel(book: book),
    );
  }
}
