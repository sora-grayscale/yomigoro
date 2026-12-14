import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_log_entry.dart';

/// The days of a month books were read on, from the pages recorded
class ReadingCalendarCard extends StatefulWidget {
  const ReadingCalendarCard({super.key, this.now});

  // the day it is, for tests
  final DateTime? now;

  @override
  State<ReadingCalendarCard> createState() => _ReadingCalendarCardState();
}

class _ReadingCalendarCardState extends State<ReadingCalendarCard> {
  late DateTime _today = _midnight(widget.now ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);

  static DateTime _midnight(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  void _moveMonth(int by) {
    setState(() => _month = DateTime(_month.year, _month.month + by));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<ReadingLogEntry>>(
      valueListenable: ReadingLog.entries,
      builder: (context, log, _) {
        // the day it is when the log changes too, e.g. after midnight
        _today = _midnight(widget.now ?? DateTime.now());
        final days = readingDays(log);
        final month = monthReading(days, _month.year, _month.month);
        final streak = readingStreak(days.keys, _today);
        final longest = longestStreak(days.keys);
        final isThisMonth =
            _month.year == _today.year && _month.month == _today.month;

        return Card.filled(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 10, 10, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        LocaleKeys.reading_calendar.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: LocaleKeys.previous_month.tr(),
                      onPressed: () => _moveMonth(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(DateFormat.yMMM(dateFormat.locale).format(_month)),
                    IconButton(
                      tooltip: LocaleKeys.next_month.tr(),
                      onPressed: isThisMonth ? null : () => _moveMonth(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Text(
                      LocaleKeys.month_reading.tr(
                        args: ['${month.days}', '${month.pages}'],
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (longest > 0)
                      Text(
                        '${LocaleKeys.reading_streak.tr(args: ['$streak'])}'
                        '　${LocaleKeys.longest_streak.tr(args: ['$longest'])}',
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _MonthGrid(
                  month: _month,
                  today: _today,
                  days: days,
                  onDayTap: (day) => _showDay(context, day),
                ),
                if (log.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    LocaleKeys.reading_calendar_empty.tr(),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDay(BuildContext context, ReadingDay day) async {
    final books = {
      for (final book in await bookCubit.getAllBooksIncludingDeleted())
        if (book.id != null) book.id!: book,
    };
    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                LocaleKeys.read_on_day.tr(args: [
                  DateFormat.MMMEd(dateFormat.locale).format(day.day),
                ]),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (final entry in day.books.entries)
              ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(books[entry.key]?.title ?? '—'),
                subtitle: _authorOf(books[entry.key]),
                trailing: entry.value > 0
                    ? Text(LocaleKeys.pages_short.tr(args: ['${entry.value}']))
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget? _authorOf(Book? book) {
    final author = book?.author;
    return author == null || author.isEmpty ? null : Text(author);
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.days,
    required this.onDayTap,
  });

  final DateTime month;
  final DateTime today;
  final Map<DateTime, ReadingDay> days;
  final void Function(ReadingDay day) onDayTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final locale = dateFormat.locale;

    // weeks from Sunday, as Japanese calendars have them
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday % 7;
    final cells = leading + daysInMonth;
    final weeks = (cells / 7).ceil();

    // the colour of a day by its pages, to the most of the month
    var most = 0;
    for (final day in days.values) {
      if (day.day.year == month.year && day.day.month == month.month) {
        if (day.pages > most) most = day.pages;
      }
    }

    Widget weekday(int index) {
      // 2023-01-01 was a Sunday
      final name = DateFormat.E(locale).format(DateTime(2023, 1, 1 + index));
      return Expanded(
        child: Center(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 12,
              color: index == 0
                  ? colors.error
                  : colors.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
      );
    }

    Widget cell(int index) {
      final number = index - leading + 1;
      if (number < 1 || number > daysInMonth) {
        return const Expanded(child: SizedBox(height: 40));
      }
      final date = DateTime(month.year, month.month, number);
      final day = days[date];
      final strength = day == null
          ? 0.0
          : most == 0
              ? 0.25
              : 0.25 + 0.75 * (day.pages / most);
      final isToday = date == today;

      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Semantics(
            label: day == null
                ? null
                : LocaleKeys.pages_short.tr(args: ['${day.pages}']),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: day == null ? null : () => onDayTap(day),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: day == null
                      ? null
                      : colors.primary.withValues(alpha: strength),
                  borderRadius: BorderRadius.circular(8),
                  border: isToday
                      ? Border.all(color: colors.primary, width: 1.5)
                      : null,
                ),
                child: Center(
                  child: Text(
                    '$number',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: day != null ? FontWeight.bold : null,
                      color: strength > 0.55 ? colors.onPrimary : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(children: [for (var i = 0; i < 7; i++) weekday(i)]),
        const SizedBox(height: 4),
        for (var week = 0; week < weeks; week++)
          Row(
            children: [
              for (var i = 0; i < 7; i++) cell(week * 7 + i),
            ],
          ),
      ],
    );
  }
}
