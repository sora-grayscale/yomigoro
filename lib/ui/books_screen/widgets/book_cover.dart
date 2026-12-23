import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';

/// The cover of a book, filling the space it is given (2 by 3 on the
/// shelf): its picture, else one made of its title and author
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    this.heroTag,
    this.marks = 0,
    this.cacheWidth,
    this.withAuthor = true,
  });

  final Book book;

  /// Flies to the cover on the screen of the book; made covers stay
  final String? heroTag;

  /// How many rows of marks are over the top of the cover, which a made
  /// title is kept clear of
  final int marks;

  /// For small covers, not to hold large pictures
  final int? cacheWidth;

  /// Whether a made cover says the author, who may be written under it
  final bool withAuthor;

  /// All a cover alone says, for screen readers
  static String label(Book book) => [
        book.title,
        if (book.subtitle?.isNotEmpty == true) book.subtitle!,
        if (book.author.isNotEmpty) book.author,
      ].join('、');

  @override
  Widget build(BuildContext context) {
    final file = book.getCoverFile();
    final made = TitleCover(
      title: book.title,
      // the volume first, books of a series differ by it alone
      foot: [
        if (book.subtitle?.isNotEmpty == true) book.subtitle!,
        if (withAuthor && book.author.isNotEmpty) book.author,
      ].join(' · '),
      top: marks == 0 ? 0 : 4 + marks * 20,
    );
    final radius = BorderRadius.circular(diaryCoverRadius);
    Widget cover = ClipRRect(
      borderRadius: radius,
      child: Stack(fit: StackFit.expand, children: [
        if (file == null)
          made
        else
          Image.file(
            file,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (_, __, ___) => made,
            frameBuilder: (context, child, frame, atOnce) => atOnce
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: context.motion(AppMotion.medium),
                    curve: AppMotion.enter,
                    child: child,
                  ),
          ),
        // a pale cover has an edge on a pale page
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.12),
              width: 0.5,
            ),
          ),
        ),
      ]),
    );
    if (file != null && heroTag != null) {
      cover = Hero(
        tag: heroTag!,
        transitionOnUserGestures: true,
        flightShuttleBuilder: buildCoverHeroFlight,
        child: cover,
      );
    }
    return cover;
  }
}
