import 'package:flutter/material.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';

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
    // nothing beside the cover says what it is
    return Semantics(
      container: true,
      button: true,
      label: [
        book.title,
        if (book.subtitle?.isNotEmpty == true) book.subtitle!,
        if (book.author.isNotEmpty) book.author,
      ].join('、'),
      child: InkWell(
        onTap: onPressed,
        onLongPress: onLongPressed,
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        child: BookCover(book: book, heroTag: heroTag),
      ),
    );
  }
}
