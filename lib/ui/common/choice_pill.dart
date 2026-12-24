import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_theme.dart';

/// Quiet until it is on, then in the accent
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
      backgroundColor: AppTheme.chipColor(colors, false),
      selectedColor: AppTheme.chipColor(colors, true),
      labelStyle: TextStyle(
        color: selected ? colors.primary : colors.onSurface,
        fontWeight: selected ? FontWeight.w600 : null,
      ),
      onSelected: onSelected,
    );
  }
}
