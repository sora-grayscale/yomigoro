import 'dart:math';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// A step between the lines of a chart up to [most]: 1, 2 or 5 times a
/// power of ten, for two to four lines; whole, as books are
int chartStep(int most) {
  var power = 1;
  while (true) {
    for (final times in [1, 2, 5]) {
      if (times * power * 4 >= most) return times * power;
    }
    power *= 10;
  }
}

/// The highest line of a chart up to [most]
int chartTop(int most) => (most / chartStep(most)).ceil() * chartStep(most);

/// The books or pages finished in each month, by the format of the books.
/// A month with any opens the books of it.
class MonthChart extends StatelessWidget {
  const MonthChart({
    super.key,
    required this.paper,
    required this.ebooks,
    required this.audiobooks,
    required this.valueText,
    this.beside = 1,
    this.onMonthTap,
  });

  /// Twelve of each, from January
  final List<int> paper;
  final List<int> ebooks;
  final List<int> audiobooks;

  /// A value with its unit: 12冊
  final String Function(String number) valueText;

  /// The most of another chart above or under this one, for the months of
  /// both to be in line
  final int beside;

  /// With the month, 1 to 12
  final ValueChanged<int>? onMonthTap;

  /// No values, for what has no formats
  static const none = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

  static const _leastPlot = 132.0;

  /// One hue in steps, far enough apart for any colour of the theme and
  /// any eyes (the legend has the numbers too)
  static List<Color> colorsOf(BuildContext context) {
    final theme = Theme.of(context);
    Color step(double share) => Color.lerp(
        theme.scaffoldBackgroundColor, theme.colorScheme.primary, share)!;
    return [step(1), step(0.72), step(0.46)];
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final numbers = NumberFormat.decimalPattern(dateFormat.locale);
    final colors = colorsOf(context);
    final series = [paper, ebooks, audiobooks];
    final names = [
      LocaleKeys.book_format_paper_plural.tr(),
      LocaleKeys.book_format_ebook_plural.tr(),
      LocaleKeys.book_format_audiobook_plural.tr(),
    ];
    final sums = [
      for (final values in series) values.fold<int>(0, (a, b) => a + b),
    ];
    final totals = [
      for (var i = 0; i < 12; i++) paper[i] + ebooks[i] + audiobooks[i],
    ];
    final most = totals.reduce(max);
    if (most == 0) return const SizedBox.shrink();

    final step = chartStep(most);
    final top = chartTop(most);
    final lines = top ~/ step;
    final scaler = MediaQuery.textScalerOf(context);
    Size sizeOf(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final labelStyle = style.meta;
    final valueStyle = style.caption;
    final axis = [top, chartTop(max(1, beside))]
        .map((e) => sizeOf(numbers.format(e), labelStyle))
        .reduce((a, b) => a.width > b.width ? a : b);
    // room over the highest line for the number of the highest month
    final head = sizeOf(numbers.format(most), valueStyle).height + 4;
    // the numbers of the lines aren't over one another
    final plot = max(_leastPlot, lines * (axis.height + 4));
    final highest = totals.indexOf(most);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth - axis.width - 8;
          final slot = width / 12;
          final bar = min(16.0, slot * 0.6);
          final months = [
            for (var i = 1; i <= 12; i++)
              DateFormat.MMM(dateFormat.locale).format(DateTime(2000, i)),
          ];
          final widest =
              months.map((e) => sizeOf(e, labelStyle).width).reduce(max) + 4;
          // every month named when there's room, else some
          final every = [1, 2, 3, 6]
              .firstWhere((e) => slot * e >= widest, orElse: () => 12);
          final foot = axis.height + 6;
          double heightOf(int value) => plot * value / top;

          Widget month(int i) {
            final parts = [
              for (var s = 0; s < 3; s++)
                if (series[s][i] > 0) s,
            ];
            final whole = heightOf(totals[i]);
            // the space between the parts is taken from the bar
            final gaps = whole > parts.length * 4 ? 2.0 : 0.0;
            final drawn = whole - gaps * max(0, parts.length - 1);
            return SizedBox(
              width: bar,
              height: max(totals[i] > 0 ? 2 : 0, whole),
              child: Column(
                children: [
                  for (final s in parts.reversed) ...[
                    if (s != parts.last) SizedBox(height: gaps),
                    Expanded(
                      flex: max(
                          1, (drawn * 100 * series[s][i] / totals[i]).round()),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors[s],
                          borderRadius: s == parts.last
                              ? const BorderRadius.vertical(
                                  top: Radius.circular(4))
                              : null,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }

          return SizedBox(
            height: head + plot + foot,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i <= lines; i++) ...[
                  Positioned(
                    left: 0,
                    width: width,
                    bottom: foot + plot * i / lines,
                    child: Container(
                      height: 1,
                      color: style.colors.outlineVariant
                          .withValues(alpha: i == 0 ? 1 : 0.5),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: foot + plot * i / lines - axis.height / 2,
                    child: ExcludeSemantics(
                      child: Text(numbers.format(i * step), style: labelStyle),
                    ),
                  ),
                ],
                for (var i = 0; i < 12; i++) ...[
                  Positioned(
                    left: slot * i,
                    width: slot,
                    top: 0,
                    bottom: 0,
                    child: _Month(
                      label: '${months[i]} '
                          '${valueText(numbers.format(totals[i]))}',
                      onTap: totals[i] == 0 || onMonthTap == null
                          ? null
                          : () => onMonthTap!(i + 1),
                      child: Padding(
                        padding: EdgeInsets.only(bottom: foot),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: month(i),
                        ),
                      ),
                    ),
                  ),
                  if (i % every == 0)
                    Positioned(
                      // as wide as the months it stands for, centred
                      left: max(0, slot * i + slot / 2 - widest / 2),
                      width: widest,
                      bottom: 0,
                      // wider than the month itself: a tap on the name is
                      // for it, not for the one beside it
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: totals[i] == 0 || onMonthTap == null
                            ? () {}
                            : () => onMonthTap!(i + 1),
                        child: ExcludeSemantics(
                          child: Text(
                            months[i],
                            style: labelStyle,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ),
                ],
                // only the highest month has its number
                Positioned(
                  left: 0,
                  width: width,
                  bottom: foot + heightOf(most) + 2,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Align(
                        alignment: _over(slot * (highest + 0.5), width,
                            sizeOf(numbers.format(most), valueStyle).width),
                        // not struck through by a line
                        child: ColoredBox(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          child: Text(numbers.format(most), style: valueStyle),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        // only paper books need no name
        if (sums[1] > 0 || sums[2] > 0) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              for (var s = 0; s < 3; s++)
                if (sums[s] > 0)
                  Text.rich(
                      TextSpan(children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: colors[s],
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        TextSpan(
                          text:
                              '${names[s]} ${valueText(numbers.format(sums[s]))}',
                        ),
                      ]),
                      style: style.meta),
            ],
          ),
        ],
      ],
    );
  }

  /// Centred over [x], kept inside [width]
  static Alignment _over(double x, double width, double text) {
    final room = width - text;
    if (room <= 0) return Alignment.center;
    final left = (x - text / 2).clamp(0.0, room);
    return Alignment(left / room * 2 - 1, 0);
  }
}

class _Month extends StatelessWidget {
  const _Month({required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: label,
      button: onTap != null,
      onTap: onTap,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          excludeFromSemantics: true,
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: child,
        ),
      ),
    );
  }
}
