import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/widgets/stat_section.dart';

/// e.g. the authors read the most, with the number of books of each
class TopCounts extends StatelessWidget {
  const TopCounts({
    super.key,
    required this.title,
    required this.counts,
    this.onTap,
    this.ranked = true,
  });

  final String title;
  final List<MapEntry<String, int>> counts;
  final void Function(String name)? onTap;

  // numbered as 1. 2. 3.
  final bool ranked;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final most = counts.fold<int>(0, (a, b) => max(a, b.value));

    return StatSection(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < counts.length; i++)
            Semantics(
              button: onTap != null,
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: onTap != null ? () => onTap!(counts[i].key) : null,
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(minHeight: onTap != null ? 48 : 0),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (ranked) ...[
                              Text('${i + 1}', style: style.meta),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Text(
                                counts[i].key,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: style.caption,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              LocaleKeys.series_books_count
                                  .tr(args: ['${counts[i].value}']),
                              style: style.meta,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // how many to the most of them
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: most == 0 ? 0 : counts[i].value / most,
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: style.colors.primary,
                                borderRadius:
                                    const BorderRadiusDirectional.horizontal(
                                  end: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
