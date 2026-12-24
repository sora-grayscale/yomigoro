import 'package:flutter/material.dart';

/// The layers of the app: a page, what is set apart on it as a card, and
/// the parts to press. All are neutral, colour is for what can be done.
class AppSurfaces {
  AppSurfaces(BuildContext context) : _colors = Theme.of(context).colorScheme;

  final ColorScheme _colors;

  bool get _light => _colors.brightness == Brightness.light;

  /// Under cards
  Color get grouped =>
      _light ? _colors.surfaceContainerLow : _colors.surfaceContainerLowest;

  Color get card =>
      _light ? _colors.surfaceContainerLowest : _colors.surfaceContainerLow;

  /// A card on a sheet, which in the dark is as light as one on a page
  Color get sheetCard =>
      _light ? _colors.surfaceContainerLowest : _colors.surfaceContainerHigh;

  /// What a choice slides in
  Color get track => _colors.onSurface.withValues(alpha: _light ? 0.07 : 0.12);

  Color get thumb =>
      _light ? _colors.surfaceContainerLowest : const Color(0xff5A5A60);
}

/// What belongs together, on a card
class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(top: 12),
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? color;
  final VoidCallback? onTap;

  static const radius = 16.0;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Material(
          color: color ?? AppSurfaces(context).card,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? Padding(padding: padding, child: child)
              : InkWell(
                  onTap: onTap,
                  child: Padding(padding: padding, child: child),
                ),
        ),
      );
}
