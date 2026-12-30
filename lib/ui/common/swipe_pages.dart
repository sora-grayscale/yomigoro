import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_motion.dart';

/// The pages of what is chosen with the segments above them, also gone
/// through by swiping sideways. A list going sideways in a page is scrolled
/// itself.
class SwipePages<T> extends StatefulWidget {
  const SwipePages({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelected,
    required this.builder,
    this.keep = false,
  });

  final List<T> values;
  final T selected;

  /// Told of a page swiped to, once more than half of it is seen
  final ValueChanged<T> onSelected;
  final Widget Function(BuildContext context, T value) builder;

  /// Whether a page stays as it was left while another is seen
  final bool keep;

  @override
  State<SwipePages<T>> createState() => _SwipePagesState<T>();
}

class _SwipePagesState<T> extends State<SwipePages<T>> {
  late int _at = widget.values.indexOf(widget.selected);
  late final _pages = PageController(initialPage: _at, keepPage: false);
  // the last going to a page chosen elsewhere, while it goes on
  Object? _going;

  @override
  void didUpdateWidget(SwipePages<T> old) {
    super.didUpdateWidget(old);
    final index = widget.values.indexOf(widget.selected);
    if (index == _at) return;
    // the pages between aren't built only to pass by
    final slide = (index - _at).abs() == 1 && !context.reduceMotion;
    _at = index;
    final going = _going = Object();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || going != _going) return;
      if (slide) {
        await _pages.animateToPage(index,
            duration: AppMotion.medium, curve: AppMotion.enter);
      } else {
        _pages.jumpToPage(index);
      }
      if (going == _going) _going = null;
    });
  }

  void _seen(int index) {
    if (_going != null || index == _at) return;
    _at = index;
    widget.onSelected(widget.values[index]);
  }

  // one caught on its way and pulled back is where it was, which the view
  // doesn't tell
  bool _onEnd(ScrollEndNotification end) {
    if (end.depth == 0) _seen(_pages.page!.round());
    return false;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: _onEnd,
        child: PageView.builder(
          controller: _pages,
          onPageChanged: _seen,
          itemCount: widget.values.length,
          itemBuilder: (_, index) => Builder(
            key: ValueKey(widget.values[index]),
            // what is on two of the pages flies from the one chosen
            builder: (context) => HeroMode(
              enabled: widget.values[index] == widget.selected,
              child: _Kept(
                keep: widget.keep,
                child: widget.builder(context, widget.values[index]),
              ),
            ),
          ),
        ),
      );
}

class _Kept extends StatefulWidget {
  const _Kept({required this.keep, required this.child});

  final bool keep;
  final Widget child;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => widget.keep;

  @override
  void didUpdateWidget(_Kept old) {
    super.didUpdateWidget(old);
    if (old.keep != widget.keep) updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
