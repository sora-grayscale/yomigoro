import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

/// The stars of a rating. The empty ones are a line only, so that they are
/// told apart whatever the accent is.
RatingWidget ratingStars(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return RatingWidget(
    full: Icon(Icons.star_rounded, color: colors.primary),
    half: Icon(Icons.star_half_rounded, color: colors.primary),
    empty: Icon(Icons.star_outline_rounded, color: colors.outline),
  );
}
