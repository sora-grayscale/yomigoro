import 'dart:async';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/ui/common/surfaces.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:openreads/ui/statistics_screen/widgets/book_records.dart';
import 'package:openreads/ui/statistics_screen/widgets/stats_header.dart';

/// A month of all that was read and seen: the covers of the works seen and
/// the books finished on its days, and a line under the days read on. A
/// cover is an event, so a book read for ten days isn't there ten times.
class CoversCalendar extends StatefulWidget {
  const CoversCalendar(
      {super.key, required this.books, this.year, this.of = StatsOf.all});

  /// The books of the shelf, not the copies of the statistics
  final List<Book> books;

  /// The year whose months are shown, null for all
  final int? year;

  /// Whether books, works seen or both are on it
  final StatsOf of;

  @override
  State<CoversCalendar> createState() => _CoversCalendarState();
}

class _CoversCalendarState extends State<CoversCalendar>
    with WidgetsBindingObserver {
  // 2026-12, kept while the app runs; null is the month of today
  static String? _chosen;
  // of a year, when only one is shown: the same for books and works
  static final _chosenOf = <int, String>{};
  // which way the months go, for the one coming in
  bool _forward = true;
  Timer? _midnight;

  String get _month => widget.year == null
      ? _chosen ?? _now
      : _chosenOf[widget.year] ?? _lastOfYear(widget.year!);
  static String get _now => Diary.today().substring(0, 7);

  @override
  void initState() {
    super.initState();
    // the settings of the posters, when the diary wasn't opened yet
    DiaryCovers.load();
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

  // what the calendar is of, the rest as if it weren't there
  DiaryFile get _diary =>
      widget.of.hasSeen ? Diary.current.value : const DiaryFile([], []);
  List<ReadingLogEntry> get _log =>
      widget.of.hasBooks ? ReadingLog.entries.value : const [];
  List<Book> get _books => widget.of.hasBooks ? widget.books : const [];

  static String _step(String month, int by) {
    final date = DateTime(
        int.parse(month.substring(0, 4)), int.parse(month.substring(5)) + by);
    return diaryDay(date).substring(0, 7);
  }

  /// The month of all that was read and seen, the newest first
  List<String> _months() => {
        ...diaryMonths(_diary.entries),
        for (final day in booksFinishedByDay(_books).keys) day.substring(0, 7),
        for (final entry in _log)
          ReadingLogEntry.dayKey(entry.day).substring(0, 7),
      }.where((month) => widget.year == null || _in(month)).toList()
        ..sort((a, b) => b.compareTo(a));

  bool _in(String month) => int.parse(month.substring(0, 4)) == widget.year;

  static String _digits(int year) => '$year'.padLeft(4, '0');

  /// This month in this year, else the last with something in it
  String _lastOfYear(int year) {
    if (_in(_now)) return _now;
    final months = _months();
    return months.isEmpty ? '${_digits(year)}-12' : months.first;
  }

  void _show(String month) => setState(() {
        _forward = month.compareTo(_month) > 0;
        if (widget.year == null) {
          _chosen = month == _now ? null : month;
        } else {
          _chosenOf[widget.year!] = month;
        }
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
            if (widget.year == null) ...[
              ListTile(
                leading: const Icon(Icons.today_rounded),
                title: Text(LocaleKeys.diary_calendar_now.tr()),
                onTap: () => Navigator.pop(sheetContext, now),
              ),
              ListTile(
                leading: const Icon(Icons.date_range_rounded),
                title: Text(LocaleKeys.diary_calendar_other.tr()),
                onTap: () async {
                  final month = await pickDiaryMonth(sheetContext, _month,
                      LocaleKeys.diary_calendar_other.tr());
                  if (month != null && sheetContext.mounted) {
                    Navigator.pop(sheetContext, month);
                  }
                },
              ),
              if (months.isNotEmpty) const Divider(),
            ],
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
    // the page can be selected as text, but not days to press
    return SelectionContainer.disabled(
      child: ListenableBuilder(
        listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
        builder: (context, _) => WhenShown(builder: _build),
      ),
    );
  }

  Widget _build(BuildContext context) {
    final diary = _diary;
    final log = readingDays(_log);
    final finished = booksFinishedByDay(_books);
    final months = _months();
    final today = Diary.today();
    final now = today.substring(0, 7);
    // back as far as dates can be chosen, for what was seen before the
    // diary; on to this month, or to later entries
    final newest =
        months.isEmpty || months.first.compareTo(now) < 0 ? now : months.first;
    final year = widget.year;
    final back =
        _month.compareTo(year == null ? '1900-01' : '${_digits(year)}-01') > 0;
    final on = _month.compareTo(newest) < 0 &&
        (year == null || _month.compareTo('${_digits(year)}-12') < 0);
    final still = MediaQuery.disableAnimationsOf(context);
    final style = DiaryText(context);

    return GroupCard(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        padding: const EdgeInsets.symmetric(vertical: 10),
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
          MonthTotals(month: _month, diary: diary, log: log),
          const SizedBox(height: 12),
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
              page: this.context,
              place: '${widget.year ?? 'all'}',
              of: widget.of,
              month: _month,
              today: today,
              diary: diary,
              log: {
                for (final day in log.values)
                  if (ReadingLogEntry.dayKey(day.day).startsWith(_month))
                    ReadingLogEntry.dayKey(day.day): day,
              },
              finished: finished,
              books: {
                for (final book in _books)
                  if (book.id != null) book.id!: book,
              },
            ),
          ),
          if (months.isEmpty) ...[
            const SizedBox(height: 8),
            Text(LocaleKeys.calendar_empty.tr(), style: style.meta),
          ],
        ],
      ),
    );
  }
}

/// The days and pages read in a month, and how much was seen
class MonthTotals extends StatelessWidget {
  const MonthTotals({
    super.key,
    required this.month,
    required this.diary,
    required this.log,
  });

  final String month;
  final DiaryFile diary;
  final Map<DateTime, ReadingDay> log;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final numbers =
        NumberFormat.decimalPattern(Localizations.localeOf(context).toString());
    final read = monthReading(
        log, int.parse(month.substring(0, 4)), int.parse(month.substring(5)));
    final works = {for (final work in diary.works) work['id']: work};
    final seen = [
      for (final entry in diary.entries)
        if (entry['type'] == diaryViewing &&
            '${entry['date'] ?? ''}'.startsWith(month))
          works[entry['work_id']],
    ];
    final episodes = seen.any((work) => work != null && diaryEpisodic(work));
    // what a film-only or a book-only month doesn't have isn't told
    if (read.days == 0 && seen.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 12,
      children: [
        if (read.days > 0)
          Text(
            LocaleKeys.calendar_read.tr(args: [
              LocaleKeys.month_reading
                  .tr(args: ['${read.days}', numbers.format(read.pages)]),
            ]),
            style: style.meta,
          ),
        if (seen.isNotEmpty)
          Text(
            LocaleKeys.calendar_seen.tr(args: [
              (episodes ? LocaleKeys.diary_count : LocaleKeys.diary_month_count)
                  .tr(args: ['${seen.length}']),
            ]),
            style: style.meta,
          ),
      ],
    );
  }
}

/// The cover of a work or a book on a day, as wide as asked for
typedef _Cover = Widget Function(double width);

_Cover _workCover(DiaryRow work) =>
    (width) => DiaryCoverImage(work: work, width: width);

_Cover _bookCover(BuildContext context, Book book) {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  return (width) => SizedBox(
        width: width,
        height: width * 1.5,
        child: BookCover(book: book, cacheWidth: (width * ratio).ceil()),
      );
}

class _Month extends StatelessWidget {
  const _Month({
    super.key,
    required this.page,
    required this.place,
    required this.month,
    required this.today,
    required this.diary,
    required this.log,
    required this.finished,
    required this.books,
    required this.of,
  });

  final StatsOf of;

  /// Stays when the month is another, for what is opened from a day
  final BuildContext page;

  /// Tells the covers of this calendar from those of another beside it
  final String place;
  final String month;
  final String today;

  final DiaryFile diary;

  /// The days of this month read on, by day
  final Map<String, ReadingDay> log;
  final Map<String, List<Book>> finished;
  final Map<int, Book> books;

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
    // read this month but not finished in it, so on no day of it
    final done = {
      for (final day in finished.entries)
        if (day.key.startsWith(month))
          for (final book in day.value) book.id,
    };
    final reading = {
      for (final day in log.values)
        for (final id in day.books.keys)
          if (books[id] != null && !done.contains(id)) id,
    };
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
    var most = 1;
    for (final day in log.values) {
      if (day.pages > most) most = day.pages;
    }

    return LayoutBuilder(builder: (context, box) {
      // no larger than covers on the wall
      final width = ((box.maxWidth - _gap * 6) / 7).clamp(0.0, 110.0);

      String? dateOf(int index) {
        final day = index - leading + 1;
        return day < 1 || day > length
            ? null
            : '$month-${'$day'.padLeft(2, '0')}';
      }

      Widget cell(int index) {
        final date = dateOf(index);
        if (date == null) return SizedBox(width: width);
        final seen = [
          for (final id in days[date] ?? const <String>[])
            if (works[id] != null) works[id]!,
        ];
        final read = finished[date] ?? const <Book>[];
        final tag = 'day $place $date';
        return _Day(
          // of the one in front: another may be by the time of coming back
          tag: seen.isNotEmpty
              ? '$tag ${seen.first['id']}'
              : '$tag book ${read.isEmpty ? '' : read.first.id}',
          date: date,
          today: today,
          width: width,
          titles: [
            for (final work in seen) '${work['title']}',
            for (final book in read) book.title,
          ],
          pages: log[date]?.pages,
          covers: [
            for (final work in seen) _workCover(work),
            for (final book in read) _bookCover(context, book),
          ],
          onOpen: () => _showDay(page, date, log[date], read, books, tag, of),
        );
      }

      Widget row(List<Widget> cells) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: cells,
          );

      // the days read on, one line through days in a row, stronger the
      // more pages were read
      Widget line(int week) {
        Color? ink(int index) {
          final day = log[dateOf(index)];
          return day == null
              ? null
              : Color.alphaBlend(
                  style.colors.primary
                      .withValues(alpha: 0.55 + 0.45 * (day.pages / most)),
                  Theme.of(context).scaffoldBackgroundColor);
        }

        const end = Radius.circular(1.5);
        return SizedBox(
          height: 3,
          child: Row(
            children: [
              for (var i = week * 7; i < week * 7 + 7; i++) ...[
                Container(
                  width: width,
                  decoration: BoxDecoration(
                    color: ink(i),
                    borderRadius: BorderRadius.horizontal(
                      left:
                          i % 7 == 0 || ink(i - 1) == null ? end : Radius.zero,
                      right:
                          i % 7 == 6 || ink(i + 1) == null ? end : Radius.zero,
                    ),
                  ),
                ),
                if (i % 7 < 6)
                  Expanded(
                    child: Container(
                      color:
                          ink(i) == null || ink(i + 1) == null ? null : ink(i),
                    ),
                  ),
              ],
            ],
          ),
        );
      }

      Widget shelf(String title, List<Widget> covers) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: style.meta),
                const SizedBox(height: 8),
                Wrap(spacing: _gap, runSpacing: _gap, children: covers),
              ],
            ),
          );

      Widget onShelf(
              String title, String tag, _Cover cover, VoidCallback onTap) =>
          Semantics(
            button: true,
            label: title,
            onTap: onTap,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(diaryCoverRadius),
              onTap: onTap,
              child: DiaryCoverHero(tag: tag, child: cover(width)),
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
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(name, style: style.meta),
                  ),
                ),
            ]),
          ),
          for (var week = 0; week < weeks; week++) ...[
            const SizedBox(height: _gap),
            row([for (var i = 0; i < 7; i++) cell(week * 7 + i)]),
            const SizedBox(height: 3),
            line(week),
          ],
          if (reading.isNotEmpty)
            shelf(LocaleKeys.calendar_reading.tr(), [
              for (final id in reading)
                onShelf(
                  books[id]!.title,
                  'calendar $place $id',
                  _bookCover(context, books[id]!),
                  () => openShelfBook(page, id, 'calendar $place $id'),
                ),
            ]),
          if (undated.isNotEmpty)
            shelf(LocaleKeys.diary_calendar_undated.tr(), [
              for (final work in undated)
                onShelf(
                  '${work['title']}',
                  'undated $place ${work['id']}',
                  _workCover(work),
                  () => openDiaryWork(page, work['id'],
                      from: 'undated $place ${work['id']}'),
                ),
            ]),
        ],
      );
    });
  }
}

/// A day: the cover of what was seen or finished on it, another behind
/// when there are more, or its number
class _Day extends StatelessWidget {
  const _Day({
    required this.tag,
    required this.date,
    required this.today,
    required this.width,
    required this.titles,
    required this.pages,
    required this.covers,
    required this.onOpen,
  });

  /// Of the cover seen on it
  final String tag;
  final String date;
  final String today;
  final double width;
  final List<String> titles;

  /// Read on the day, null when it wasn't read on
  final int? pages;
  final List<_Cover> covers;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ahead = date.compareTo(today) > 0;
    final isToday = date == today;
    final day = '${int.parse(date.substring(8))}';
    final label = [
      diaryDateText(context, date),
      ...titles,
      if (pages != null)
        LocaleKeys.calendar_read.tr(args: [
          LocaleKeys.pages_short.tr(args: ['$pages'])
        ])
      else if (titles.isEmpty)
        LocaleKeys.diary_calendar_none.tr(),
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
    if (covers.isEmpty) {
      face = Container(
        decoration: BoxDecoration(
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
      final several = covers.length > 1;
      final front = several ? width - 6 : width;
      face = Stack(
        children: [
          if (several)
            Positioned(
              right: 0,
              top: 0,
              child: Opacity(
                opacity: 0.55,
                child: covers[1](front),
              ),
            ),
          Positioned(
            left: 0,
            bottom: 0,
            child: DiaryCoverHero(tag: tag, child: covers.first(front)),
          ),
          Positioned(left: 2, bottom: 2, child: mark(day)),
          if (several)
            Positioned(right: 2, top: 2, child: mark('+${covers.length - 1}')),
        ],
      );
    }

    // days ahead have nothing to log yet
    final onTap = covers.isEmpty && pages == null && ahead ? null : onOpen;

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

/// What was felt and read on a day, and a way to log something seen on it
Future<void> _showDay(BuildContext context, String date, ReadingDay? read,
    List<Book> finished, Map<int, Book> books, String tag, StatsOf of) {
  final done = {for (final book in finished) book.id};
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => ValueListenableBuilder<DiaryFile>(
      valueListenable: Diary.current,
      builder: (sheetContext, diary, _) {
        final items = [
          if (of.hasSeen)
            for (final item in diaryItems(sheetContext, diary))
              if (item.entry != null && item.entry!['date'] == date) item,
        ];

        Widget book(Book? book, int? pages, bool done) => _BookRow(
              book: book,
              pages: pages,
              finished: done,
              onTap: book?.id == null
                  ? null
                  : () {
                      Navigator.pop(sheetContext);
                      openShelfBook(context, book!.id!, '$tag book ${book.id}');
                    },
            );

        return ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.only(
                bottom: 24 + MediaQuery.paddingOf(sheetContext).bottom),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(diaryDateText(sheetContext, date),
                    style: DiaryText(sheetContext).heading),
              ),
              for (final item in items)
                DiaryEntryItem(
                  item: item,
                  dated: false,
                  onOpenWork: () {
                    Navigator.pop(sheetContext);
                    final id = item.entry!['work_id'];
                    openDiaryWork(context, id, from: '$tag $id');
                  },
                ),
              for (final each in finished)
                book(each, read?.books[each.id], true),
              for (final each in (read?.books ?? const <int, int>{}).entries)
                if (!done.contains(each.key))
                  book(books[each.key], each.value, false),
              if (items.isEmpty && finished.isEmpty && read == null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(LocaleKeys.diary_calendar_none.tr(),
                      style: DiaryText(sheetContext).meta),
                ),
              if (of.hasBooks &&
                  date.compareTo(Diary.today()) <= 0 &&
                  read == null)
                _ReadThisDay(books: books.values, day: DateTime.parse(date)),
              // marked by hand, which can have been a mistake
              for (final entry in ReadingLog.entries.value)
                if (of.hasBooks &&
                    entry.isMark &&
                    entry.day == DateTime.parse(date) &&
                    !done.contains(entry.bookId) &&
                    books[entry.bookId] != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          ReadingLog.unmarkDay(books[entry.bookId]!, entry.day);
                        },
                        child: Text(LocaleKeys.calendar_unmark
                            .tr(args: [books[entry.bookId]!.title])),
                      ),
                    ),
                  ),
              if (of.hasSeen && date.compareTo(Diary.today()) <= 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: Text(LocaleKeys.diary_calendar_record.tr()),
                    onPressed: () => showEntrySheet(sheetContext, date: date),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

/// Says that a day was read on, for one whose pages weren't kept
class _ReadThisDay extends StatefulWidget {
  const _ReadThisDay({required this.books, required this.day});

  final Iterable<Book> books;
  final DateTime day;

  @override
  State<_ReadThisDay> createState() => _ReadThisDayState();
}

class _ReadThisDayState extends State<_ReadThisDay> {
  late final Book? _book = bookReadOn(widget.books, widget.day);
  bool _marked = false;
  bool _saving = false;

  Future<void> _change() async {
    if (_saving) return;
    _saving = true;
    try {
      _marked
          ? await ReadingLog.unmarkDay(_book!, widget.day)
          : await ReadingLog.markDay(_book!, widget.day);
      if (mounted) setState(() => _marked = !_marked);
    } finally {
      _saving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    if (book == null) return const SizedBox.shrink();
    return Column(children: [
      if (_marked)
        _BookRow(book: book, pages: null, finished: false, onTap: null),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: Icon(_marked ? Icons.undo_rounded : Icons.menu_book_rounded),
            label: Text(
              _marked
                  ? LocaleKeys.undo.tr()
                  : LocaleKeys.calendar_read_this_day.tr(args: [book.title]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: _change,
          ),
        ),
      ),
    ]);
  }
}

/// A book of a day: finished on it, or the pages read
class _BookRow extends StatelessWidget {
  const _BookRow({
    required this.book,
    required this.pages,
    required this.finished,
    required this.onTap,
  });

  /// null for one deleted from the shelf since
  final Book? book;
  final int? pages;
  final bool finished;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final book = this.book;
    final line = [
      if (finished) LocaleKeys.books_finished.tr(),
      if (pages != null && pages! > 0)
        LocaleKeys.pages_short.tr(args: ['$pages']),
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          children: [
            if (book == null)
              const SizedBox(width: 44)
            else
              ExcludeSemantics(child: _bookCover(context, book)(44)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book?.title ?? LocaleKeys.calendar_deleted_book.tr(),
                      style: style.title),
                  if (book != null && book.author.isNotEmpty)
                    Text(book.author, style: style.meta),
                  if (line.isNotEmpty) Text(line, style: style.accent),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
