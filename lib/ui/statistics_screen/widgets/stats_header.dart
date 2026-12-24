import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// What the statistics are of
enum StatsOf {
  all,
  books,
  seen;

  bool get hasBooks => this != StatsOf.seen;
  bool get hasSeen => this != StatsOf.books;

  String get label {
    switch (this) {
      case StatsOf.all:
        return LocaleKeys.diary_kind_all.tr();
      case StatsOf.books:
        return LocaleKeys.friend_books.tr();
      case StatsOf.seen:
        return LocaleKeys.diary.tr();
    }
  }
}

/// Above the statistics, and there while they are scrolled: what all of the
/// page is of, and of which year
class StatsHeader extends StatelessWidget {
  const StatsHeader({
    super.key,
    required this.of,
    required this.onOf,
    required this.years,
    required this.year,
    required this.onYear,
  });

  /// Null where there is only one kind of records
  final StatsOf? of;
  final ValueChanged<StatsOf> onOf;

  final List<int> years;

  /// Null for all
  final int? year;
  final ValueChanged<int?> onYear;

  @override
  Widget build(BuildContext context) {
    // nothing to choose
    if (of == null && years.isEmpty) return const SizedBox.shrink();
    final kinds = of == null
        ? null
        : Semantics(
            container: true,
            label: LocaleKeys.stats_of.tr(),
            child: SegmentedButton<StatsOf>(
              showSelectedIcon: false,
              segments: [
                for (final value in StatsOf.values)
                  ButtonSegment(
                    value: value,
                    label: Text(value.label, maxLines: 1),
                  ),
              ],
              selected: {of!},
              onSelectionChanged: (chosen) => onOf(chosen.first),
            ),
          );
    final yearMenu = years.isEmpty ? null : _yearMenu(context);
    // beside each other while there is room for the words
    final wide = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) >=
        340;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
      child: kinds != null && !wide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                kinds,
                if (yearMenu != null)
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: yearMenu),
              ],
            )
          : Row(children: [
              if (kinds != null) ...[
                Expanded(child: kinds),
                const SizedBox(width: 12),
              ],
              if (yearMenu != null) yearMenu,
            ]),
    );
  }

  static String _text(int? year) =>
      year == null ? LocaleKeys.stats_all_years.tr() : '$year';

  Widget _yearMenu(BuildContext context) {
    final style = DiaryText(context);
    return PopupMenuButton<VoidCallback>(
      tooltip: LocaleKeys.stats_year.tr(),
      position: PopupMenuPosition.under,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final each in [null, ...years])
          CheckedPopupMenuItem(
            checked: each == year,
            value: () => onYear(each),
            child: Text(_text(each)),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_text(year), style: style.title),
          Icon(Icons.keyboard_arrow_down_rounded,
              size: 20, color: style.colors.onSurfaceVariant),
        ]),
      ),
    );
  }
}
