import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/ui/common/surfaces.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/reading_timeline.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/common/swipe_pages.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/widgets/book_records.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';
import 'package:openreads/ui/statistics_screen/widgets/stats_header.dart';

/// All that was read and seen, by day, the newest first
Route<void> readingLogRoute(List<Book> books,
        {StatsOf of = StatsOf.all, int? year}) =>
    MaterialPageRoute(
      builder: (_) => StreamBuilder<List<Book>>(
        stream: bookCubit.allBooks,
        initialData: bookCubit.allBooksNow ?? books,
        builder: (context, shelf) =>
            ReadingLogScreen(books: shelf.data ?? books, of: of, year: year),
      ),
    );

/// A line of the log: a heading, or a book or a work of a day
class _Row {
  _Row(this.date, {this.book, this.item, this.sameDay = false});

  /// 2026-12-21, or the month, the year or '' of a heading
  final String date;
  final BookOnDay? book;
  final DiaryItem? item;

  /// Whether the day is told by the row above
  final bool sameDay;

  bool get isHeading => book == null && item == null;
}

/// The rows of [year], or of all; no more than [days] days when given
List<_Row> _rowsOf(
  BuildContext context,
  List<Book> books,
  DiaryFile diary, {
  bool read = true,
  bool seen = true,
  int? year,
  int? days,
}) {
  final booksOf = read
      ? booksOnDays(books, ReadingLog.entries.value)
      : const <String, List<BookOnDay>>{};
  final itemsOf = <String, List<DiaryItem>>{};
  if (seen) {
    for (final item in diaryItems(context, diary)) {
      final entry = item.entry;
      if (entry == null) continue;
      itemsOf.putIfAbsent(entry['date'] as String? ?? '', () => []).add(item);
    }
  }

  // a month without its day comes after its days, and no date last
  final dates = {...booksOf.keys, ...itemsOf.keys}
      .where((e) => year == null || e.startsWith('$year'.padLeft(4, '0')))
      .where((e) => days == null || e.length == 10)
      .toList()
    ..sort((a, b) => b.compareTo(a));
  final rows = <_Row>[];
  String? heading;
  for (final date in days == null ? dates : dates.take(days)) {
    final month = date.length > 7 ? date.substring(0, 7) : date;
    // of the last days, only one that isn't in this month is told
    if (month != heading &&
        (days == null ||
            heading != null ||
            month != Diary.today().substring(0, 7))) {
      rows.add(_Row(month));
    }
    heading = month;
    var sameDay = false;
    for (final item in itemsOf[date] ?? const <DiaryItem>[]) {
      rows.add(_Row(date, item: item, sameDay: sameDay));
      sameDay = true;
    }
    for (final book in booksOf[date] ?? const <BookOnDay>[]) {
      rows.add(_Row(date, book: book, sameDay: sameDay));
      sameDay = true;
    }
  }
  return rows;
}

Widget _rowOf(BuildContext context, _Row row, String place,
        {bool flush = false}) =>
    Padding(
      // what is of one day stays together
      padding: EdgeInsets.only(top: row.sameDay ? 0 : 8),
      child: _contentOf(context, row, place, flush),
    );

Widget _contentOf(BuildContext context, _Row row, String place, bool flush) {
  if (row.isHeading) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(diaryDateHeading(context, row.date),
          style: DiaryText(context).meta),
    );
  }
  final item = row.item;
  if (item != null) {
    final tag = '$place ${DiaryEntryItem.tagOf(item.entry!)}';
    return DiaryEntryItem(
      item: item,
      sameDay: row.sameDay,
      heroTag: tag,
      flush: flush,
      onOpenWork: () =>
          openDiaryWork(context, item.entry!['work_id'], from: tag),
    );
  }
  return _BookOfDay(row.book!,
      date: row.sameDay ? '' : row.date,
      tag: '$place ${row.date}',
      flush: flush);
}

/// The last days of the log, under the calendar, and the way to all of it
class LatestLog extends StatelessWidget {
  const LatestLog(
      {super.key, required this.books, this.year, this.of = StatsOf.all});

  final List<Book> books;
  final int? year;
  final StatsOf of;

  static const days = 3;

  /// A day can have an import of hundreds
  static const most = 8;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
        builder: (context, _) {
          final rows = _rowsOf(context, books, Diary.current.value,
              read: of.hasBooks, seen: of.hasSeen, year: year, days: days);
          // those with no day are only in all of it
          if (rows.isEmpty &&
              (year != null ||
                  !of.hasSeen ||
                  Diary.current.value.entries.isEmpty)) {
            return const SizedBox.shrink();
          }
          return GroupCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context)
                          .push(readingLogRoute(books, of: of, year: year)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                                (of == StatsOf.seen
                                        ? LocaleKeys.seen_log
                                        : LocaleKeys.reading_log)
                                    .tr(),
                                style: DiaryText(context).heading),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color:
                                  DiaryText(context).colors.onSurfaceVariant),
                        ]),
                      ),
                    ),
                  ),
                  for (final row in rows.take(most))
                    _rowOf(context, row, 'latest ${year ?? 'all'}',
                        flush: true),
                ],
              ));
        },
      );
}

class ReadingLogScreen extends StatefulWidget {
  const ReadingLogScreen(
      {super.key, required this.books, this.of = StatsOf.all, this.year});

  final List<Book> books;

  /// What is shown at first, and of which year
  final StatsOf of;
  final int? year;

  @override
  State<ReadingLogScreen> createState() => _ReadingLogScreenState();
}

class _ReadingLogScreenState extends State<ReadingLogScreen> {
  late StatsOf _of = widget.of;
  late int? _year = widget.year;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
        builder: (context, _) => _build(context),
      );

  Widget _build(BuildContext context) {
    final diary = Diary.current.value;
    final log = readingDays(ReadingLog.entries.value);
    final hasSeen = diary.entries.isNotEmpty;
    final of = hasSeen ? _of : StatsOf.all;
    final years = {
      for (final date in booksOnDays(widget.books, ReadingLog.entries.value)
          .keys
          .followedBy(diary.entries.map((e) => '${e['date'] ?? ''}')))
        if (date.length >= 4) int.parse(date.substring(0, 4)),
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    final year = years.contains(_year) ? _year : null;
    void choose(StatsOf value) => setState(() => _of = value);
    return Scaffold(
      appBar: AppBar(
        title: Text(
            (of == StatsOf.seen ? LocaleKeys.seen_log : LocaleKeys.reading_log)
                .tr()),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatsHeader(
              of: hasSeen ? of : null,
              onOf: choose,
              years: years,
              year: year,
              onYear: (value) => setState(() => _year = value),
            ),
            Expanded(
              child: SwipePages<StatsOf>(
                // anew when the choice comes or goes
                key: ValueKey(hasSeen),
                values: hasSeen ? StatsOf.values : const [StatsOf.all],
                selected: of,
                onSelected: choose,
                builder: (context, of) =>
                    _buildLog(context, diary, log, of, year),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLog(BuildContext context, DiaryFile diary,
      Map<DateTime, ReadingDay> log, StatsOf of, int? year) {
    final rows = _rowsOf(context, widget.books, diary,
        read: of.hasBooks, seen: of.hasSeen, year: year);
    // the rows of each heading, which stays while they are scrolled
    final months = <List<_Row>>[];
    for (final row in rows) {
      if (row.isHeading) months.add([]);
      months.last.add(row);
    }
    return CustomScrollView(slivers: [
      if (rows.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(LocaleKeys.calendar_empty.tr(),
                style: DiaryText(context).meta),
          ),
        ),
      for (final month in months)
        SliverMainAxisGroup(slivers: [
          PinnedHeaderSliver(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(diaryDateHeading(context, month.first.date),
                    style: DiaryText(context).heading),
              ),
            ),
          ),
          if (month.first.date.length == 7)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: MonthTotals(
                  month: month.first.date,
                  diary: !of.hasSeen
                      ? const DiaryFile(<DiaryRow>[], <DiaryRow>[])
                      : diary,
                  log: of.hasBooks ? log : const {},
                ),
              ),
            ),
          SliverList.builder(
            itemCount: month.length - 1,
            itemBuilder: (context, index) =>
                _rowOf(context, month[index + 1], 'log'),
          ),
        ]),
      SliverPadding(
        padding:
            EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      ),
    ]);
  }
}

/// A book of a day: the pages read, small, or that it was begun or
/// finished, and what was thought of it when that was the last time
class _BookOfDay extends StatelessWidget {
  const _BookOfDay(this.day,
      {required this.date, required this.tag, required this.flush});

  final BookOnDay day;

  /// Empty when it is told above
  final String date;
  final String tag;

  /// Without a margin, where the page has one
  final bool flush;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final book = day.book;
    final log = day.log;
    final rating = day.last ? book?.rating : null;
    final review = day.last ? book?.myReview?.trim() : null;
    final accent = [
      if (day.finished)
        LocaleKeys.books_finished.tr()
      else if (day.started)
        LocaleKeys.log_started.tr(),
      if (rating != null && rating > 0) diaryRatingText(rating),
    ].join(' ');
    final pages = log == null || log.pages == 0
        ? null
        : LocaleKeys.pages_more.tr(args: ['${log.pages}']);
    final hero = '$tag ${day.bookId}';
    // the words need the room when they are large
    final room = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 40.0 : 56.0;
    // what is looked for stands out from the days it was only read on
    final event = day.finished || day.started;
    final width = event ? room : 28.0;
    return InkWell(
      onTap:
          book == null ? null : () => openShelfBook(context, day.bookId, hero),
      child: Padding(
        padding: flush
            ? EdgeInsets.symmetric(vertical: event ? 10 : 6)
            : EdgeInsets.fromLTRB(12, event ? 10 : 6, 20, event ? 10 : 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DiaryDay(date),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book?.title ?? LocaleKeys.calendar_deleted_book.tr(),
                    maxLines: event ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.title,
                  ),
                  if (accent.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(accent, style: style.accent),
                  ],
                  if (pages != null) ...[
                    SizedBox(height: event ? 4 : 0),
                    Text(pages, style: style.meta),
                  ],
                  if (review != null && review.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      review,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: style.feeling,
                    ),
                  ],
                ],
              ),
            ),
            if (book != null) ...[
              const SizedBox(width: 16),
              Container(
                width: room,
                alignment: AlignmentDirectional.topEnd,
                padding: EdgeInsets.only(top: event ? 4 : 2),
                child: ExcludeSemantics(
                  child: SizedBox(
                    width: width,
                    height: width * 1.5,
                    child: BookCover(
                      book: book,
                      heroTag: hero,
                      cacheWidth:
                          (width * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
