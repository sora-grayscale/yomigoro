import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';

/// The cover of a book, filling the space it is given (2 by 3 on the
/// shelf): its picture, else one made of its title and author
class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.book, this.heroTag});

  final Book book;

  /// Flies to the cover on the screen of the book; made covers stay
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final file = book.getCoverFile();
    final made = TitleCover(title: book.title, foot: book.author);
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
