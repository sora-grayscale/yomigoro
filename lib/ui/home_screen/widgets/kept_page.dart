import 'package:flutter/material.dart';

/// [kept] stays built while [other] is shown over it, e.g. the shelf with
/// its tab, scroll and filters as they were when coming back to it. While
/// hidden it isn't painted, tapped, focused, read out or animated, its
/// heroes don't fly, and its lists aren't scrolled by the page's own
/// scrolling (a status bar tap, a Page Down key).
class KeptPage extends StatefulWidget {
  const KeptPage({super.key, required this.kept, this.other});

  final Widget kept;

  /// Shown instead of [kept], built anew each time
  final Widget? other;

  @override
  State<KeptPage> createState() => _KeptPageState();
}

class _KeptPageState extends State<KeptPage> {
  // what the hidden lists are attached to instead of the page's
  final _hidden = ScrollController();

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.other == null;
    final primary = PrimaryScrollController.maybeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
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
                  child: widget.kept,
                ),
              ),
            ),
          ),
        ),
        if (widget.other != null) widget.other!,
      ],
    );
  }
}
