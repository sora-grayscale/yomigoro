import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/ui/common/surfaces.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_year.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/seen_month_screen.dart';
import 'package:openreads/ui/statistics_screen/widgets/month_chart.dart';
import 'package:openreads/ui/statistics_screen/widgets/stat_figures.dart';
import 'package:openreads/ui/statistics_screen/widgets/stat_section.dart';

/// What was seen in [year], in all years when null: how many of each kind,
/// in which months, and the works liked the most
class SeenYear extends StatelessWidget {
  const SeenYear(
      {super.key, required this.diary, this.year, this.figuresOnly = false});

  final DiaryFile diary;
  final int? year;

  /// Without the months and the works
  final bool figuresOnly;

  /// Rated this or more, a work is one liked
  static const _liked = 40;
  static const _most = 8;

  @override
  Widget build(BuildContext context) {
    final seen = DiaryYear.of(
        diary.works, diary.entries, year?.toString().padLeft(4, '0') ?? '');
    final numbers = NumberFormat.decimalPattern(dateFormat.locale);
    final works = {for (final work in diary.works) work['id']: work};
    final liked =
        seen.rated.where((e) => e.value >= _liked).take(_most).toList();
    final ratings = seen.rated.fold<int>(0, (a, b) => a + b.value);
    final episodes =
        seen.kinds.any((e) => e.kind == diaryDrama || e.kind == diaryAnime);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupCard(
          margin: EdgeInsets.only(top: figuresOnly ? 0 : 12),
          padding: EdgeInsets.all(figuresOnly ? 0 : 16),
          child: StatFigures([
            for (final kind in seen.kinds)
              StatFigure(
                diaryKindText(kind.kind),
                numbers.format(kind.works),
                unit: [
                  LocaleKeys.stats_works.tr(),
                  // episodes, or seen again
                  if (kind.viewings > kind.works)
                    LocaleKeys.stats_viewings
                        .tr(args: [numbers.format(kind.viewings)]),
                ].join(' · '),
              ),
            if (seen.rated.isNotEmpty)
              StatFigure(
                LocaleKeys.average_rating.tr(),
                diaryRatingText((ratings / seen.rated.length).round()),
              ),
          ]),
        ),
        if (!figuresOnly && seen.months.any((e) => e > 0))
          StatSection(
            title: LocaleKeys.stats_seen_by_month.tr(),
            child: MonthChart(
              paper: seen.months,
              ebooks: MonthChart.none,
              audiobooks: MonthChart.none,
              valueText: (number) =>
                  (episodes ? LocaleKeys.diary_count : LocaleKeys.diary_times)
                      .tr(args: [number]),
              onMonthTap: (month) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SeenMonthScreen(year: year, month: month),
                ),
              ),
            ),
          ),
        if (!figuresOnly && liked.isNotEmpty)
          StatSection(
            title: LocaleKeys.stats_liked.tr(),
            child: _Liked(
              works: [
                for (final work in liked) MapEntry(works[work.key]!, work.value)
              ],
              place: '${year ?? 'all'}',
            ),
          ),
      ],
    );
  }
}

/// Covers with their title and rating, the best first
class _Liked extends StatelessWidget {
  const _Liked({required this.works, required this.place});

  final List<MapEntry<DiaryRow, int>> works;

  /// Tells the covers of a year from those of another
  final String place;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    const gap = 12.0;
    return LayoutBuilder(builder: (context, constraints) {
      final needed = MediaQuery.textScalerOf(context).scale(1) * 60;
      final columns = constraints.maxWidth >= needed * 4 + gap * 3 ? 4 : 2;
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
          .floorToDouble()
          .clamp(0.0, columns == 4 ? 132.0 : 180.0);
      return Wrap(
        spacing: gap,
        runSpacing: 16,
        children: [
          for (final work in works)
            SizedBox(
              width: width,
              child: _work(context, work.key, work.value, width, style),
            ),
        ],
      );
    });
  }

  Widget _work(BuildContext context, DiaryRow work, int rating, double width,
      DiaryText style) {
    final tag = 'stats-$place-${work['id']}';
    void open() => openDiaryWork(context, work['id'], from: tag);
    return Semantics(
      container: true,
      button: true,
      label: '${work['title']}、${diaryRatingText(rating)}',
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DiaryCoverHero(
              tag: tag,
              child: DiaryCoverImage(work: work, width: width),
            ),
            const SizedBox(height: 6),
            Text(
              '${work['title']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.caption,
            ),
            Text(diaryRatingText(rating), style: style.accent),
          ],
        ),
      ),
    );
  }
}
