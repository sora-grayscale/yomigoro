import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// Three covers across a phone, more on a wider screen
Widget diaryWorksSliver(
    BuildContext context, List<Widget> works, bool grid, double width) {
  final delegate = SliverChildBuilderDelegate(
    (_, index) => works[index],
    childCount: works.length,
  );
  if (!grid) return SliverList(delegate: delegate);
  const gap = 8.0;
  // two when the words under them are large
  final least = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 2 : 3;
  final across = max(least, (width - 32 + gap) ~/ (132 + gap));
  final cover = (width - 32 - gap * (across - 1)) / across;
  return SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    sliver: SliverGrid(
      delegate: delegate,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: across,
        crossAxisSpacing: gap,
        mainAxisSpacing: 16,
        mainAxisExtent: cover * 1.5 + DiaryWorkTile.captionHeight(context),
      ),
    ),
  );
}

/// A work of the list: its kind when told, title, year and creators, its
/// rating and how often it was seen
class DiaryWorkRow extends StatelessWidget {
  const DiaryWorkRow({
    super.key,
    required this.work,
    required this.summary,
    required this.showKind,
    required this.onTap,
  });

  final DiaryRow work;
  final DiarySummary summary;
  final bool showKind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final line = diaryWorkLine(work, kind: showKind);
    final locale = Localizations.localeOf(context).toString();
    final last = summary.lastDate;
    final trailing = [
      if (summary.rating != null) diaryRatingText(summary.rating!),
      // episodes aren't seeing it again
      if (diaryEpisodic(work) && summary.times > 0)
        LocaleKeys.diary_count.tr(args: ['${summary.times}'])
      else if (summary.times > 1)
        LocaleKeys.diary_times.tr(args: ['${summary.times}']),
    ].join(' · ');
    // the list is in the order of these
    final when = last == null
        ? null
        : last.length == 10
            ? DateFormat.yMd(locale).format(DateTime.parse(last))
            : diaryDateText(context, last);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 20, 8),
        child: Row(
          children: [
            DiaryCoverImage(work: work, width: 44),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(work['title'] as String, style: style.title),
                  if (line.isNotEmpty) Text(line, style: style.meta),
                ],
              ),
            ),
            if (trailing.isNotEmpty || when != null) ...[
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (trailing.isNotEmpty) Text(trailing, style: style.accent),
                  if (when != null) Text(when, style: style.meta),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A cover on the wall of works, its title and rating under it
class DiaryWorkTile extends StatelessWidget {
  const DiaryWorkTile({
    super.key,
    required this.work,
    required this.summary,
    required this.onTap,
  });

  final DiaryRow work;
  final DiarySummary summary;
  final VoidCallback onTap;

  /// Of the two lines under a cover, at the size of text chosen
  static double captionHeight(BuildContext context) =>
      8 + MediaQuery.textScalerOf(context).scale(36);

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final line = [
      if (summary.rating != null) diaryRatingText(summary.rating!),
      // episodes aren't seeing it again
      if (diaryEpisodic(work) && summary.times > 0)
        LocaleKeys.diary_count.tr(args: ['${summary.times}'])
      else if (summary.times > 1)
        LocaleKeys.diary_times.tr(args: ['${summary.times}']),
    ].join('  ');
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (_, box) => Hero(
                tag: 'cover ${work['id']}',
                child: DiaryCoverImage(work: work, width: box.maxWidth),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              work['title'] as String,
              style: style.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (line.isNotEmpty)
              Text(line,
                  style: style.accent,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
