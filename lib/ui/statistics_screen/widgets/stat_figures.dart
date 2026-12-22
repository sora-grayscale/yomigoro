import 'dart:math';

import 'package:flutter/material.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// A number to read at a glance: 312 ページ, 平均ページ数
class StatFigure {
  const StatFigure(this.label, this.value, {this.unit});

  final String label;
  final String value;
  final String? unit;
}

/// Numbers side by side, as many to a line as there is room for
class StatFigures extends StatelessWidget {
  const StatFigures(this.figures, {super.key, this.most = 3});

  final List<StatFigure> figures;

  /// To a line
  final int most;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    const gap = 12.0;
    return LayoutBuilder(builder: (context, constraints) {
      final needed =
          MediaQuery.textScalerOf(context).scale(1) * (most > 3 ? 60 : 100);
      final columns = ((constraints.maxWidth + gap) / (needed + gap))
          .floor()
          .clamp(1, max(1, most));
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
          .floorToDouble();
      return Wrap(
        spacing: gap,
        runSpacing: 16,
        children: [
          for (final figure in figures)
            SizedBox(
              width: width,
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(figure.label, style: style.meta),
                    const SizedBox(height: 2),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: figure.value, style: style.heading),
                      if (figure.unit != null)
                        TextSpan(text: ' ${figure.unit}', style: style.meta),
                    ])),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}
