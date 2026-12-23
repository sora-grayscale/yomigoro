import 'package:flutter/material.dart';

/// The pages of the bar at the bottom, of which the one at [index] is
/// shown. A page is built when it's first gone to and stays built, with its
/// scroll, filters and what was opened as they were when coming back to it.
/// While hidden it isn't painted, tapped, focused, read out or animated, its
/// heroes don't fly, and its lists aren't scrolled by the page's own
/// scrolling (a status bar tap, a Page Down key).
class KeptPages extends StatefulWidget {
  const KeptPages({super.key, required this.index, required this.pages});

  final int index;
  final List<Widget> pages;

  /// Whether the page [context] is in is the one shown; the page is built
  /// again when that changes. True outside of [KeptPages].
  static bool shownOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Shown>()?.shown ?? true;

  @override
  State<KeptPages> createState() => _KeptPagesState();
}

class _Shown extends InheritedWidget {
  const _Shown({required this.shown, required super.child});

  final bool shown;

  @override
  bool updateShouldNotify(_Shown old) => shown != old.shown;
}

/// Built only while its page is the one shown: hidden, it stays as it was
/// last, and what changed meanwhile is there when it's shown again.
class WhenShown extends StatefulWidget {
  const WhenShown({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<WhenShown> createState() => _WhenShownState();
}

class _WhenShownState extends State<WhenShown> {
  Widget? _last;

  @override
  Widget build(BuildContext context) {
    final last = _last;
    if (last != null && !KeptPages.shownOf(context)) return last;
    return _last = widget.builder(context);
  }
}

class _KeptPagesState extends State<KeptPages> {
  // what the hidden lists are attached to instead of the page's
  final _hidden = ScrollController();

  final _visited = <int>{};

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  Widget _page(int index, ScrollController? primary) {
    final shown = index == widget.index;
    return Offstage(
      key: ValueKey(index),
      offstage: !shown,
      child: ExcludeFocus(
        excluding: !shown,
        child: TickerMode(
          enabled: shown,
          child: HeroMode(
            enabled: shown,
            // the same widget either way, so the lists keep their place
            // as they move from one controller to the other
            child: PrimaryScrollController(
              controller: shown && primary != null ? primary : _hidden,
              child: _Shown(shown: shown, child: widget.pages[index]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    final primary = PrimaryScrollController.maybeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.pages.length; i++)
          if (_visited.contains(i)) _page(i, primary),
      ],
    );
  }
}
