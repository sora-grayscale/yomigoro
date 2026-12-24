import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/themes/app_theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  test('words can be read on every layer, whatever the accent', () {
    for (final seed in [
      const Color(0xff3548C8),
      const Color(0xff6B6B6B),
      Colors.yellow,
      Colors.pink,
      Colors.green,
      Colors.black,
      Colors.white,
      Colors.cyan,
    ]) {
      for (final theme in [
        AppTheme.light(seed: seed),
        AppTheme.dark(seed: seed),
        AppTheme.dark(seed: seed, amoled: true),
      ]) {
        final colors = theme.colorScheme;
        void readable(Color ink, Color layer) =>
            expect(_contrast(ink, layer), greaterThanOrEqualTo(4.5),
                reason: '$seed ${colors.brightness} $ink on $layer');
        for (final layer in [
          colors.surface,
          colors.surfaceContainerLowest,
          colors.surfaceContainerLow,
          colors.surfaceContainerHigh,
        ]) {
          readable(colors.onSurface, layer);
          readable(colors.onSurfaceVariant, layer);
          readable(colors.primary, layer);
          // what is chosen
          readable(colors.primary,
              Color.alphaBlend(colors.primary.withValues(alpha: 0.14), layer));
          // the empty stars
          expect(_contrast(colors.outline, layer), greaterThanOrEqualTo(3));
          // the layers have no colour of their own
          expect((layer.r - layer.b).abs(), lessThan(0.03));
        }
        readable(colors.onPrimary, colors.primary);
      }
    }
  });
}
