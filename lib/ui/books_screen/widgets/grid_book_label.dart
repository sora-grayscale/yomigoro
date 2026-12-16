import 'package:flutter/material.dart';
import 'package:openreads/model/book.dart';

/// Lay out a single paragraph so the title gets the available lines first.
/// Even a four-column grid at large text sizes keeps the full spoken label.
class GridBookLabel extends StatelessWidget {
  const GridBookLabel({super.key, required this.book, this.compact = false});

  final Book book;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = [
      book.title,
      if (book.subtitle?.isNotEmpty == true) book.subtitle!
    ].join(' ');
    return Text.rich(
      TextSpan(text: title, children: [
        if (book.author.isNotEmpty)
          TextSpan(
              text: '\n${book.author}',
              style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: compact ? 11 : 13,
                  fontWeight: FontWeight.normal)),
      ]),
      style: TextStyle(
          color: colors.onSurface,
          fontSize: compact ? 12 : 15,
          fontWeight: FontWeight.bold),
      overflow: TextOverflow.ellipsis,
      maxLines: compact ? 4 : 8,
      semanticsLabel: '$title、${book.author}',
    );
  }
}
