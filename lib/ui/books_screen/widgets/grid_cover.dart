import 'dart:io';

import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/themes/app_motion.dart';

class GridCover extends StatelessWidget {
  const GridCover({super.key, required this.heroTag, required this.file});

  final String heroTag;
  final File file;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: heroTag,
      transitionOnUserGestures: true,
      flightShuttleBuilder: buildCoverHeroFlight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          file,
          fit: BoxFit.cover,
          frameBuilder: (
            BuildContext context,
            Widget child,
            int? frame,
            bool wasSynchronouslyLoaded,
          ) {
            if (wasSynchronouslyLoaded) {
              return child;
            }
            return AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: context.motion(AppMotion.medium),
              curve: AppMotion.enter,
              child: child,
            );
          },
        ),
      ),
    );
  }
}
