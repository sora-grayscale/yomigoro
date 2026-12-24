import 'package:flutter/material.dart';

/// Quiet until it is on, then the strongest of the row
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      side: BorderSide.none,
      backgroundColor: colors.surfaceContainerHigh,
      selectedColor: colors.inverseSurface,
      labelStyle: TextStyle(
        color: selected ? colors.onInverseSurface : colors.onSurface,
        fontWeight: selected ? FontWeight.w600 : null,
      ),
      onSelected: onSelected,
    );
  }
}
