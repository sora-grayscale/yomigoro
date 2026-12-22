import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Whether the top and bottom bars of the home screen are out of the way:
/// hidden while a long list is scrolled down, back when it's scrolled up,
/// at either end, or when the page changes. Lists that fit the screen
/// (or nearly) never hide them.
class BarsHidden extends ValueNotifier<bool> {
  BarsHidden() : super(false);

  /// How much more than the screen a list must have before the bars go
  static const minExtent = 240.0;

  /// Reads a scroll notification of a vertical list; horizontal ones (the
  /// tabs of the shelf) are not about the bars.
  bool onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    if (notification is UserScrollNotification) {
      switch (notification.direction) {
        case ScrollDirection.reverse:
          if (metrics.maxScrollExtent >= minExtent) value = true;
          break;
        case ScrollDirection.forward:
          value = false;
          break;
        case ScrollDirection.idle:
          if (metrics.pixels <= metrics.minScrollExtent ||
              metrics.pixels >= metrics.maxScrollExtent) {
            value = false;
          }
          break;
      }
    }
    return false;
  }

  void show() => value = false;
}

/// An app bar that slides up out of the screen while [hidden]. It keeps
/// its size, so the body (which extends behind it) doesn't move.
class HidingAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HidingAppBar({super.key, required this.hidden, required this.child});

  final ValueListenable<bool> hidden;
  final PreferredSizeWidget child;

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hidden,
      builder: (context, hidden, _) => AnimatedSlide(
        offset: hidden ? const Offset(0, -1) : Offset.zero,
        duration: _duration(context),
        curve: Curves.easeInOut,
        child: child,
      ),
    );
  }
}

/// A bottom bar that folds to nothing while [hidden], so the body gets
/// its height.
class HidingBottomBar extends StatelessWidget {
  const HidingBottomBar({super.key, required this.hidden, required this.child});

  final ValueListenable<bool> hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hidden,
      builder: (context, hidden, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: hidden ? 0 : 1),
        duration: _duration(context),
        curve: Curves.easeInOut,
        builder: (context, shown, child) => ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: shown,
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

Duration _duration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
