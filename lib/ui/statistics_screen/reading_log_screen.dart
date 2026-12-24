import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/reading_timeline.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/common/choice_pill.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/widgets/book_records.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';

/// All that was read and seen, by day, the newest first
Future<void> openReadingLog(BuildContext context, List<Book> books) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => StreamBuilder<List<Book>>(
        stream: bookCubit.allBooks,
        initialData: bookCubit.allBooksNow ?? books,
        builder: (context, shelf) =>
            ReadingLogScreen(books: shelf.data ?? books),
      ),
    ));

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
    if (month != heading && days == null) rows.add(_Row(month));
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
    {bool flush = false}) {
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
  const LatestLog({super.key, required this.books, this.year});

  final List<Book> books;
  final int? year;

  static const days = 3;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
        builder: (context, _) {
          final rows = _rowsOf(context, books, Diary.current.value,
              year: year, days: days);
          if (rows.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 28),
              Text(LocaleKeys.reading_log.tr(),
                  style: DiaryText(context).heading),
              const SizedBox(height: 4),
              for (final row in rows)
                _rowOf(context, row, 'latest ${year ?? 'all'}', flush: true),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  style: TextButton.styleFrom(
                      padding: const EdgeInsetsDirectional.only(end: 12)),
                  onPressed: () => openReadingLog(context, books),
                  child: Text(LocaleKeys.reading_log_all.tr()),
                ),
              ),
            ],
          );
        },
      );
}

class ReadingLogScreen extends StatefulWidget {
  const ReadingLogScreen({super.key, required this.books});

  final List<Book> books;

  @override
  State<ReadingLogScreen> createState() => _ReadingLogScreenState();
}

class _ReadingLogScreenState extends State<ReadingLogScreen> {
  // null for books and works together
  bool? _booksOnly;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(LocaleKeys.reading_log.tr())),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
            builder: (context, _) => _build(context),
          ),
        ),
      );

  Widget _build(BuildContext context) {
    final diary = Diary.current.value;
    final log = readingDays(ReadingLog.entries.value);
    final rows = _rowsOf(context, widget.books, diary,
        read: _booksOnly != false, seen: _booksOnly != true);
    Widget pill(bool? booksOnly, String label) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoicePill(
            label: label,
            selected: _booksOnly == booksOnly,
            onSelected: (_) => setState(() => _booksOnly = booksOnly),
          ),
        );
    return ListView.builder(
      padding:
          EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: rows.length + 1 + (rows.isEmpty ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == 0) {
          return diary.entries.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Wrap(children: [
                    pill(null, LocaleKeys.diary_kind_all.tr()),
                    pill(true, LocaleKeys.friend_books.tr()),
                    pill(false, LocaleKeys.diary.tr()),
                  ]),
                );
        }
        if (rows.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text(LocaleKeys.calendar_empty.tr(),
                style: DiaryText(context).meta),
          );
        }
        final row = rows[index - 1];
        if (!row.isHeading) return _rowOf(context, row, 'log');
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(diaryDateHeading(context, row.date),
                  style: DiaryText(context).heading),
              if (row.date.length == 7)
                MonthTotals(
                  month: row.date,
                  diary: _booksOnly == true
                      ? const DiaryFile(<DiaryRow>[], <DiaryRow>[])
                      : diary,
                  log: _booksOnly == false ? const {} : log,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A book of a day: from which page to which, begun or finished, and what
/// was thought of it when that was the last time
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
        : [
            LocaleKeys.log_pages.tr(args: ['${log.fromPage}', '${log.toPage}']),
            LocaleKeys.pages_more.tr(args: ['${log.pages}']),
          ].join(' · ');
    final hero = '$tag ${day.bookId}';
    // the words need the room when they are large
    final room = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 40.0 : 56.0;
    // a book finished stands out from the days it was read on
    final width = day.finished ? room : 36.0;
    return InkWell(
      onTap:
          book == null ? null : () => openShelfBook(context, day.bookId, hero),
      child: Padding(
        padding: flush
            ? const EdgeInsets.symmetric(vertical: 10)
            : const EdgeInsets.fromLTRB(12, 10, 20, 10),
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
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: style.title,
                  ),
                  if (accent.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(accent, style: style.accent),
                  ],
                  if (pages != null) ...[
                    const SizedBox(height: 4),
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
                padding: const EdgeInsets.only(top: 4),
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
