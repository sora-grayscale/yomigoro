import 'dart:async';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

/// A month of the diary, the covers of what was seen on its days. A day
/// with entries opens them; one without starts an entry of that day.
class DiaryCalendar extends StatefulWidget {
  const DiaryCalendar({
    super.key,
    required this.diary,
    required this.onOpenWork,
  });

  final DiaryFile diary;
  final ValueChanged<Object?> onOpenWork;

  @override
  State<DiaryCalendar> createState() => _DiaryCalendarState();
}

class _DiaryCalendarState extends State<DiaryCalendar>
    with WidgetsBindingObserver {
  // 2026-12, kept while the app runs; null is the month of today
  static String? _chosen;
  // which way the months go, for the one coming in
  bool _forward = true;
  double _dragged = 0;
  Timer? _midnight;

  String get _month => _chosen ?? _now;
  static String get _now => Diary.today().substring(0, 7);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _awaitMidnight();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  // timers stand still while the device sleeps
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _newDay();
  }

  void _newDay() {
    setState(() {});
    _awaitMidnight();
  }

  void _awaitMidnight() {
    final now = DateTime.now();
    _midnight?.cancel();
    _midnight = Timer(
        DateTime(now.year, now.month, now.day + 1, 0, 0, 1).difference(now),
        _newDay);
  }

  static String _step(String month, int by) {
    final date = DateTime(
        int.parse(month.substring(0, 4)), int.parse(month.substring(5)) + by);
    return diaryDay(date).substring(0, 7);
  }

  void _show(String month) => setState(() {
        _forward = month.compareTo(_month) > 0;
        _chosen = month == _now ? null : month;
      });

  Future<void> _choose(List<String> months) async {
    final now = _now;
    final month = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        builder: (context, scroll) => ListView(
          controller: scroll,
          children: [
            ListTile(
              leading: const Icon(Icons.today_rounded),
              title: Text(LocaleKeys.diary_calendar_now.tr()),
              onTap: () => Navigator.pop(sheetContext, now),
            ),
            ListTile(
              leading: const Icon(Icons.date_range_rounded),
              title: Text(LocaleKeys.diary_calendar_other.tr()),
              onTap: () async {
                final month = await pickDiaryMonth(
                    sheetContext, _month, LocaleKeys.diary_calendar_other.tr());
                if (month != null && sheetContext.mounted) {
                  Navigator.pop(sheetContext, month);
                }
              },
            ),
            if (months.isNotEmpty) const Divider(),
            for (final month in months)
              ListTile(
                title: Text(diaryDateText(context, month)),
                selected: month == _month,
                onTap: () => Navigator.pop(sheetContext, month),
              ),
          ],
        ),
      ),
    );
    if (month != null && mounted) _show(month);
  }

  @override
  Widget build(BuildContext context) {
    final months = diaryMonths(widget.diary.entries);
    final today = Diary.today();
    final now = today.substring(0, 7);
    // back as far as dates can be chosen, for what was seen before the
    // diary; on to this month, or to later entries
    final newest =
        months.isEmpty || months.first.compareTo(now) < 0 ? now : months.first;
    final back = _month.compareTo('1900-01') > 0;
    final on = _month.compareTo(newest) < 0;
    final still = MediaQuery.disableAnimationsOf(context);
    final style = DiaryText(context);

    return GestureDetector(
      onHorizontalDragStart: (_) => _dragged = 0,
      onHorizontalDragUpdate: (drag) => _dragged += drag.delta.dx,
      onHorizontalDragEnd: (drag) {
        // a flick, or a slow drag of some length
        final speed = drag.primaryVelocity ?? 0;
        final way = speed.abs() > 200
            ? speed
            : _dragged.abs() > 80
                ? _dragged
                : 0;
        if (way > 0 && back) _show(_step(_month, -1));
        if (way < 0 && on) _show(_step(_month, 1));
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: LocaleKeys.diary_calendar_month.tr(),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _choose(months),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(diaryDateText(context, _month),
                                    style: style.heading),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down_rounded),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: LocaleKeys.previous_month.tr(),
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: back ? () => _show(_step(_month, -1)) : null,
              ),
              IconButton(
                tooltip: LocaleKeys.next_month.tr(),
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: on ? () => _show(_step(_month, 1)) : null,
              ),
            ],
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: const Threshold(1),
            layoutBuilder: (child, _) => child ?? const SizedBox.shrink(),
            transitionBuilder: (child, animation) => SlideTransition(
              position: Tween(
                begin: Offset(_forward ? 0.12 : -0.12, 0),
                end: Offset.zero,
              ).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: _Month(
              key: ValueKey(_month),
              month: _month,
              today: today,
              diary: widget.diary,
              onOpenWork: widget.onOpenWork,
            ),
          ),
        ],
      ),
    );
  }
}

class _Month extends StatelessWidget {
  const _Month({
    super.key,
    required this.month,
    required this.today,
    required this.diary,
    required this.onOpenWork,
  });

  final String month;
  final String today;
  final DiaryFile diary;
  final ValueChanged<Object?> onOpenWork;

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final locale = Localizations.localeOf(context).toString();
    final works = {for (final work in diary.works) work['id']: work};
    final days = diaryMonth(diary.entries, month);
    final undated = [
      for (final id in days[month] ?? const <String>[])
        if (works[id] != null) works[id]!,
    ];
    final first = DateTime.parse('$month-01');
    final length = DateTime(first.year, first.month + 1, 0).day;
    // weeks from Sunday, as Japanese calendars have them
    final leading = first.weekday % 7;
    final weeks = ((leading + length) / 7).ceil();
    // 2024-09-01 was a Sunday
    final names = [
      for (var i = 0; i < 7; i++)
        DateFormat.E(locale).format(DateTime(2024, 9, 1 + i)),
    ];

    return LayoutBuilder(builder: (context, box) {
      // no larger than covers on the wall
      final width = ((box.maxWidth - _gap * 6) / 7).clamp(0.0, 110.0);

      Widget cell(int index) {
        final day = index - leading + 1;
        if (day < 1 || day > length) return SizedBox(width: width);
        final date = '$month-${'$day'.padLeft(2, '0')}';
        return _Day(
          date: date,
          today: today,
          width: width,
          works: [
            for (final id in days[date] ?? const <String>[])
              if (works[id] != null) works[id]!,
          ],
          onOpen: () => showDiaryDay(context, date, onOpenWork),
        );
      }

      Widget row(List<Widget> cells) => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: cells,
            ),
          );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: row([
              for (final name in names)
                SizedBox(
                  width: width,
                  child: Text(name,
                      style: style.meta,
                      maxLines: 1,
                      textAlign: TextAlign.center),
                ),
            ]),
          ),
          for (var week = 0; week < weeks; week++)
            row([for (var i = 0; i < 7; i++) cell(week * 7 + i)]),
          if (undated.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(LocaleKeys.diary_calendar_undated.tr(), style: style.meta),
            const SizedBox(height: 8),
            Wrap(
              spacing: _gap,
              runSpacing: _gap,
              children: [
                for (final work in undated)
                  Semantics(
                    button: true,
                    label: '${work['title']}',
                    onTap: () => onOpenWork(work['id']),
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => onOpenWork(work['id']),
                      child: DiaryCoverImage(work: work, width: width),
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
    });
  }
}

/// A day: the cover of a work of it, another behind when there are more,
/// or its number
class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.today,
    required this.width,
    required this.works,
    required this.onOpen,
  });

  final String date;
  final String today;
  final double width;
  final List<DiaryRow> works;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ahead = date.compareTo(today) > 0;
    final isToday = date == today;
    final day = '${int.parse(date.substring(8))}';
    final label = [
      diaryDateText(context, date),
      if (works.isEmpty)
        LocaleKeys.diary_calendar_none.tr()
      else
        for (final work in works) '${work['title']}',
    ].join('、');

    // on a cover, small, as on a stamp; said in full to screen readers
    Widget mark(String text) => Container(
          constraints: const BoxConstraints(minWidth: 16),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: isToday ? colors.primary : const Color(0xB3000000),
            borderRadius: BorderRadius.circular(diaryCoverRadius),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
            style: TextStyle(
              color: isToday ? colors.onPrimary : Colors.white,
              fontSize: 11,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        );

    final Widget face;
    if (works.isEmpty) {
      face = Container(
        decoration: BoxDecoration(
          color:
              ahead ? null : colors.surfaceContainerHigh.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(diaryCoverRadius),
          border:
              isToday ? Border.all(color: colors.primary, width: 1.5) : null,
        ),
        alignment: Alignment.center,
        child: Text(
          day,
          textScaler:
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
          style: TextStyle(
            fontSize: 13,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
            color: ahead
                ? colors.onSurfaceVariant.withValues(alpha: 0.5)
                : colors.onSurfaceVariant,
          ),
        ),
      );
    } else {
      final several = works.length > 1;
      final front = several ? width - 6 : width;
      face = Stack(
        children: [
          if (several)
            Positioned(
              right: 0,
              top: 0,
              child: Opacity(
                opacity: 0.55,
                child: DiaryCoverImage(work: works[1], width: front),
              ),
            ),
          Positioned(
            left: 0,
            bottom: 0,
            child: DiaryCoverImage(work: works.first, width: front),
          ),
          Positioned(left: 2, bottom: 2, child: mark(day)),
          if (several)
            Positioned(right: 2, top: 2, child: mark('+${works.length - 1}')),
        ],
      );
    }

    // days ahead have nothing to log yet
    final onTap = works.isNotEmpty
        ? onOpen
        : ahead
            ? null
            : () => showEntrySheet(context, date: date);

    return Semantics(
      // days that can't be pressed would be read out as one
      container: true,
      button: onTap != null,
      label: label,
      // the one of the InkWell is excluded with what it holds
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        onTap: onTap,
        child: SizedBox(width: width, height: width * 1.5, child: face),
      ),
    );
  }
}

/// The entries of a day, as on the timeline, and a way to add one
Future<void> showDiaryDay(
    BuildContext context, String date, ValueChanged<Object?> onOpenWork) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ValueListenableBuilder<DiaryFile>(
      valueListenable: Diary.current,
      builder: (context, diary, _) {
        final items = [
          for (final item in diaryItems(context, diary))
            if (item.entry != null && item.entry!['date'] == date) item,
        ];
        return ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(diaryDateText(context, date),
                    style: DiaryText(context).heading),
              ),
              for (final item in items)
                DiaryEntryItem(
                  item: item,
                  onOpenWork: () {
                    Navigator.pop(context);
                    onOpenWork(item.entry!['work_id']);
                  },
                ),
              if (date.compareTo(Diary.today()) <= 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: Text(LocaleKeys.diary_calendar_record.tr()),
                    onPressed: () => showEntrySheet(context, date: date),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
