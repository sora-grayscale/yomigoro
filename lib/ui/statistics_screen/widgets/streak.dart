import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/current_read.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_year.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/books_screen/widgets/current_read.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/reading_log_screen.dart';

/// The color of a day read today, and of nothing else: 3:1 on the page and
/// on the tinted surface of either theme
Color streakSignal(ColorScheme colors) => colors.brightness == Brightness.light
    ? const Color(0xffE4521B)
    : const Color(0xffFF6B35);

/// The days read on or something was seen on, as they are now
ReadingStreak streakNow([DateTime? now]) => ReadingStreak(
      [
        ...ReadingLog.entries.value.map((e) => e.day),
        ...daysSeen(Diary.current.value),
      ],
      now ?? DateTime.now(),
    );

/// The flame and the days of a friend's streak, before the rest of a line
/// unless [alone]
List<InlineSpan> friendStreak(BuildContext context, SharedStreak streak,
    {bool alone = false}) {
  final colors = Theme.of(context).colorScheme;
  return [
    WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Icon(
        Icons.local_fire_department_rounded,
        size: 16,
        color: streak.isToday(DateTime.now())
            ? streakSignal(colors)
            : colors.onSurfaceVariant,
      ),
    ),
    TextSpan(
      text: (alone ? LocaleKeys.streak_days : LocaleKeys.friend_streak)
          .tr(args: ['${streak.days}']),
      style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w600),
    ),
    if (!alone) const TextSpan(text: ' · '),
  ];
}

/// Tells [builder] of the days read on, as they are today: the log changes,
/// and a day passes while the app is aside
class StreakBuilder extends StatefulWidget {
  const StreakBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, ReadingStreak streak) builder;

  @override
  State<StreakBuilder> createState() => _StreakBuilderState();
}

class _StreakBuilderState extends State<StreakBuilder>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([ReadingLog.entries, Diary.current]),
        builder: (context, _) => widget.builder(context, streakNow()),
      );
}

/// 「12日つづいています」, small, for beside the book being read
class StreakLine extends StatelessWidget {
  const StreakLine(this.streak, {super.key, required this.onTap});

  /// Opens the days of it
  final VoidCallback onTap;

  final ReadingStreak streak;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 20,
            color: streak.readToday
                ? streakSignal(style.colors)
                : style.colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              LocaleKeys.streak_days.tr(args: ['${streak.days}']),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.title?.copyWith(fontSize: 15),
            ),
          ),
          const SizedBox(width: 8),
        ]),
      ),
    );
  }
}

/// The days read on, at the top of the statistics: the streak, or how many
/// days of the month when there is none, and the last seven days
class StreakCard extends StatelessWidget {
  const StreakCard({super.key, required this.books});

  /// The books of the shelf, for the one being read
  final List<Book> books;

  @override
  Widget build(BuildContext context) => StreakBuilder(
        builder: (context, streak) {
          // nothing to tell of yet, or not for long
          if (streak.lately == 0) return const SizedBox.shrink();
          final colors = Theme.of(context).colorScheme;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            // the page can be selected as text, but not a button
            child: SelectionContainer.disabled(
              child: Material(
                color: colors.secondaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showStreakSheet(context, books),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(child: _Headline(streak)),
                          Icon(Icons.chevron_right_rounded,
                              color: colors.onSurfaceVariant),
                        ]),
                        const SizedBox(height: 12),
                        _Days(streak, weeks: 1),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// The number of days, large in its sentence
class _Headline extends StatelessWidget {
  const _Headline(this.streak);

  final ReadingStreak streak;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final going = streak.days >= 2;
    final number = '${going ? streak.days : streak.lately}';
    final key = going ? LocaleKeys.streak_days : LocaleKeys.streak_lately;
    final parts = key.tr(args: ['\u0000']).split('\u0000');
    return Semantics(
      label: key.tr(args: [number]),
      excludeSemantics: true,
      child: Row(children: [
        if (going) ...[
          Icon(
            Icons.local_fire_department_rounded,
            size: 32,
            color: streak.readToday
                ? streakSignal(style.colors)
                : style.colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text.rich(
            TextSpan(children: [
              if (parts.first.isNotEmpty) TextSpan(text: '${parts.first} '),
              TextSpan(
                text: number,
                style: TextStyle(
                  fontSize: going ? 44 : 32,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: style.colors.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextSpan(text: ' ${parts.last}'),
            ]),
            style: style.title,
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
          ),
        ),
      ]),
    );
  }
}

/// The days of the last [weeks] as dots under the names of the weekdays:
/// one week ends today, several are weeks of the calendar
class _Days extends StatelessWidget {
  const _Days(this.streak, {required this.weeks});

  final ReadingStreak streak;
  final int weeks;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final locale = Localizations.localeOf(context).toString();
    final today = streak.today;
    // weeks from Sunday, as the calendar below has them
    final last = weeks == 1
        ? today
        : DateTime.utc(
            today.year, today.month, today.day + 6 - today.weekday % 7);
    DateTime day(int i) =>
        DateTime.utc(last.year, last.month, last.day - weeks * 7 + 1 + i);
    final read = [
      for (var i = 0; i < weeks * 7; i++)
        if (streak.read(day(i))) day(i),
    ];

    // the days to come aren't counted, and those read are told by date
    final past = weeks * 7 - last.difference(today).inDays;
    return Semantics(
      label: [
        LocaleKeys.streak_days_read.tr(args: ['$past', '${read.length}']),
        for (final day in read) DateFormat.MMMd(locale).format(day),
      ].join('、'),
      excludeSemantics: true,
      child: Column(children: [
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                DateFormat.E(locale).format(day(i)),
                textAlign: TextAlign.center,
                maxLines: 1,
                textScaler:
                    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                style:
                    day(i) == today && weeks == 1 ? style.caption : style.meta,
              ),
            ),
        ]),
        for (var week = 0; week < weeks; week++) ...[
          SizedBox(height: weeks == 1 ? 6 : 8),
          Row(children: [
            for (var i = week * 7; i < week * 7 + 7; i++)
              Expanded(child: Center(child: _dot(context, day(i)))),
          ]),
        ],
      ]),
    );
  }

  Widget _dot(BuildContext context, DateTime day) {
    final colors = Theme.of(context).colorScheme;
    final read = streak.read(day);
    final isToday = day == streak.today;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: read
            ? (isToday ? streakSignal(colors) : colors.primary)
            : day.isAfter(streak.today)
                ? null
                : colors.onSurface.withValues(alpha: 0.08),
        border: isToday && !read
            ? Border.all(color: colors.primary, width: 1.5)
            : null,
      ),
      child: weeks == 1
          ? null
          : Text(
              '${day.day}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: read
                    ? (isToday ? Colors.black : colors.onPrimary)
                    : colors.onSurfaceVariant,
              ),
            ),
    );
  }
}

/// Five weeks of days read on, the longest streak and how it is counted
Future<void> showStreakSheet(BuildContext context, List<Book> books) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StreakSheet(books: books),
    );

class StreakSheet extends StatelessWidget {
  const StreakSheet({super.key, required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) => StreakBuilder(
        builder: (context, streak) {
          final style = DiaryText(context);
          final book = currentRead(books, ReadingLog.entries.value,
              lastPageBookId: ReadingLog.lastPageBookId);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Headline(streak),
                if (streak.longest >= 2) ...[
                  const SizedBox(height: 4),
                  Text(
                    LocaleKeys.streak_longest.tr(args: ['${streak.longest}']),
                    style: style.meta,
                  ),
                ],
                const SizedBox(height: 20),
                _Days(streak, weeks: 5),
                const SizedBox(height: 20),
                Text(LocaleKeys.streak_rule.tr(), style: style.meta),
                if (!streak.readToday && book != null) ...[
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => askCurrentPage(
                      context,
                      book,
                      onSave: (page) async {
                        // what it came to is told on the page below
                        final sheet = ModalRoute.of(context);
                        final navigator = Navigator.of(context);
                        await recordPage(context, book, page);
                        if (sheet?.isCurrent ?? false) navigator.pop();
                      },
                    ),
                    child: Text(LocaleKeys.streak_record.tr()),
                  ),
                ],
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    // what the sheet is over can be gone by now
                    final navigator = Navigator.of(context)..pop();
                    navigator.push(readingLogRoute(books));
                  },
                  child: Text(LocaleKeys.reading_log_all.tr()),
                ),
              ],
            ),
          );
        },
      );
}
