import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/ui/common/surfaces.dart';

/// One of a few, side by side: the one chosen is a tile that slides to
/// another. The only such choice in the app, so that it's known at once.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.values,
    required this.selected,
    required this.text,
    required this.onSelected,
    this.icon,
  });

  final List<T> values;
  final T selected;

  /// The words of each, or what is said of one with only an [icon]
  final String Function(T value) text;
  final IconData Function(T value)? icon;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final surfaces = AppSurfaces(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final at = values.indexOf(selected);
    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        // pressed in all of it, though the track is less high
        constraints: const BoxConstraints(minHeight: 48),
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(
            top: 5,
            bottom: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surfaces.track,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: AnimatedAlign(
                  duration:
                      still ? Duration.zero : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: AlignmentDirectional(
                      values.length < 2 ? 0 : at * 2 / (values.length - 1) - 1,
                      0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / values.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: surfaces.thumb,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F000000),
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(children: [
            for (final value in values) Expanded(child: _item(context, value)),
          ]),
        ]),
      ),
    );
  }

  Widget _item(BuildContext context, T value) {
    final colors = Theme.of(context).colorScheme;
    final chosen = value == selected;
    final color = chosen ? colors.onSurface : colors.onSurfaceVariant;
    void choose() {
      if (chosen) return;
      HapticFeedback.selectionClick();
      onSelected(value);
    }

    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: chosen,
      label: text(value),
      onTap: choose,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        onTap: choose,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Center(
              // the words stay whole when they are large
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[
                    Icon(icon!(value), size: 18, color: color),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    text(value),
                    maxLines: 1,
                    softWrap: false,
                    // or the words of one would be larger than another's
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.3),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: color,
                          fontWeight:
                              chosen ? FontWeight.w600 : FontWeight.w500,
                        ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
