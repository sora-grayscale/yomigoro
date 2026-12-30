import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// What was seen in a month of the chart: of [year], or of every year when
/// null, as the books finished in a month
class SeenMonthScreen extends StatelessWidget {
  const SeenMonthScreen({super.key, required this.month, this.year});

  /// 1 to 12
  final int month;
  final int? year;

  String get _title {
    // checked in main.dart to have date symbols
    final locale = dateFormat.locale;
    final date = DateTime(year ?? 2000, month);
    return LocaleKeys.diary_seen_in_month.tr(args: [
      (year == null ? DateFormat.MMMM(locale) : DateFormat.yMMMM(locale))
          .format(date),
    ]);
  }

  /// The viewings the bar of the chart counts
  bool _here(DiaryItem item) {
    final entry = item.entry;
    if (entry == null || item.work == null || entry['type'] != diaryViewing) {
      return false;
    }
    final date = entry['date'] as String? ?? '';
    return date.length >= 7 &&
        int.parse(date.substring(5, 7)) == month &&
        (year == null || int.parse(date.substring(0, 4)) == year);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ValueListenableBuilder<DiaryFile>(
            valueListenable: Diary.current,
            builder: (context, diary, _) => _build(context, diary),
          ),
        ),
      );

  Widget _build(BuildContext context, DiaryFile diary) {
    // of all of the diary, for the times each was seen to be right
    final items = diaryItems(context, diary).where(_here).toList();
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(LocaleKeys.diary_calendar_none.tr(),
            style: DiaryText(context).meta),
      );
    }
    String dateOf(int index) => items[index].entry!['date'] as String;
    return ListView.builder(
      padding:
          EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final date = dateOf(index);
        final tag = 'month ${DiaryEntryItem.tagOf(items[index].entry!)}';
        final item = DiaryEntryItem(
          item: items[index],
          sameDay: index > 0 && date.length == 10 && dateOf(index - 1) == date,
          heroTag: tag,
          onOpenWork: () =>
              openDiaryWork(context, items[index].entry!['work_id'], from: tag),
        );
        // the years of the month are told apart
        final first = index == 0 ||
            dateOf(index - 1).substring(0, 4) != date.substring(0, 4);
        if (year != null || !first) return item;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [DiaryHeading(diaryDateHeading(context, date)), item],
        );
      },
    );
  }
}
