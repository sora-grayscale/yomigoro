import 'dart:convert';
import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/ui/common/surfaces.dart';
import 'package:openreads/ui/common/swipe_pages.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';
import 'package:openreads/ui/statistics_screen/widgets/seen_year.dart';
import 'package:openreads/ui/statistics_screen/widgets/stats_header.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/bloc/stats_bloc/stats_bloc.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_year.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';

import 'package:openreads/model/book_read_stat.dart';
import 'package:openreads/model/book_yearly_stat.dart';
import 'package:openreads/model/yearly_challenge.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/finished_books_screen/finished_books_screen.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';
import 'package:openreads/ui/statistics_screen/reading_log_screen.dart';
import 'package:openreads/ui/statistics_screen/widgets/widgets.dart';
import 'package:openreads/ui/year_summary_screen/year_summary_screen.dart';

class Statistics extends StatefulWidget {
  /// Of the books, null when none was finished
  final StatsLoaded? state;

  /// The books of the shelf, for the calendar
  final List<Book> books;
  final Function(
    int books,
    int pages,
    int year,
  ) setChallenge;

  const Statistics({
    super.key,
    required this.state,
    required this.books,
    required this.setChallenge,
  });

  /// What was chosen, kept while the app runs
  static final of = ValueNotifier(StatsOf.all);

  /// Whether all of the numbers of the books are shown, not only the first
  static final details = ValueNotifier(false);

  @override
  State<Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<Statistics> {
  /// Null for all
  int? _year;

  List<Book> get books => widget.books;

  List<YearlyChallenge> _parseYearlyChallenges(String yearlyChallenges) {
    final challenges = List<YearlyChallenge>.empty(
      growable: true,
    );

    final jsons = yearlyChallenges.split('|||||');
    for (var json in jsons) {
      final decodedJson = jsonDecode(json);
      final yearlyChallenge = YearlyChallenge.fromJSON(decodedJson);
      challenges.add(yearlyChallenge);
    }

    return challenges;
  }

  void _openYearSummary(BuildContext context, StatsLoaded state, int year) {
    YearlyChallenge? challenge;
    final challengeState = context.read<ChallengeBloc>().state;
    if (challengeState is SetChallengeState &&
        challengeState.yearlyChallenges != null) {
      final yearlyChallenges = _parseYearlyChallenges(
        challengeState.yearlyChallenges!,
      );
      // same entry as in the challenge cards
      for (var yearlyChallenge in yearlyChallenges) {
        if (yearlyChallenge.year == year) {
          challenge = yearlyChallenge;
          break;
        }
      }
    }

    int sumForYear(List<BookReadStat> stats) {
      final statsForYear = stats.where((element) => element.year == year);

      return statsForYear.isNotEmpty
          ? statsForYear.first.values.reduce((a, b) => a + b)
          : 0;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => YearSummaryScreen(
          year: year,
          books: state.finishedBooks,
          finishedBooks: sumForYear(state.finishedBooksByMonthAllTypes),
          finishedPages: sumForYear(state.finishedPagesByMonthAllTypes),
          booksTarget: challenge?.books,
          pagesTarget: challenge?.pages,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [Diary.current, ReadingLog.entries, Statistics.of]),
        builder: (context, _) => WhenShown(
            builder: (context) => _build(context, Diary.current.value)),
      );

  Widget _build(BuildContext context, DiaryFile diary) {
    final stats = widget.state;
    final seenYears = diaryYears(diary.entries).map(int.parse).toSet();
    final log = ReadingLog.entries.value;
    final years = {
      ...?stats?.years,
      ...seenYears,
      // read on, though nothing was finished
      for (final entry in log) entry.day.year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    // all of them when the year is gone with its last book
    final year = years.contains(_year) ? _year : null;
    // the choice is there in every year, or it would come and go
    final both = (stats != null || log.isNotEmpty) &&
        diary.entries.any((e) => e['type'] == diaryViewing);
    final of = both ? Statistics.of.value : StatsOf.all;
    return ColoredBox(
        color: AppSurfaces(context).grouped,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatsHeader(
              of: both ? of : null,
              onOf: (value) => Statistics.of.value = value,
              years: years,
              year: year,
              onYear: (value) => setState(() => _year = value),
            ),
            Expanded(
              child: SwipePages<StatsOf>(
                // anew when the choice comes or goes
                key: ValueKey(both),
                values: both ? StatsOf.values : const [StatsOf.all],
                selected: of,
                onSelected: (value) => Statistics.of.value = value,
                builder: (context, of) => _buildPage(
                  context,
                  diary,
                  year,
                  of,
                  seen: year == null
                      ? diary.entries.any((e) => e['type'] == diaryViewing)
                      : seenYears.contains(year),
                ),
              ),
            ),
          ],
        ));
  }

  Widget _buildPage(
      BuildContext context, DiaryFile diary, int? year, StatsOf of,
      {required bool seen}) {
    final stats = widget.state;
    final read = of.hasBooks &&
        stats != null &&
        (year == null || stats.years.contains(year));
    final works = of.hasSeen && seen;
    // the goal of a year gone by isn't what is looked for first
    final goalFirst = year == null || year == DateTime.now().year;
    // one not set yet has nothing to show, and is only offered
    final goalSet = _hasGoal(context.watch<ChallengeBloc>().state);
    return SingleChildScrollView(
      // another page starts at its top
      key: ValueKey('$year ${of.name}'),
      // the last clear of the button to add
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // the days are of both
          if (year == null && of == StatsOf.all) StreakCard(books: books),
          if (read && goalFirst && goalSet)
            _buildReadingGoal(context, stats, year),
          // the one place to see all that was read and seen
          CoversCalendar(books: books, year: year, of: of),
          LatestLog(books: books, year: year, of: of),
          if (read && goalFirst && !goalSet)
            _buildReadingGoal(context, stats, year),
          // side by side they are only the first numbers of each, and the
          // rest is where only the one is shown
          if (read && works) ...[
            _summary(context, StatsOf.books, _buildFigures(stats, year)),
            _summary(context, StatsOf.seen,
                SeenYear(diary: diary, year: year, figuresOnly: true)),
          ] else if (works)
            SeenYear(diary: diary, year: year)
          else if (read) ...[
            GroupCard(child: _buildFigures(stats, year)),
            if (!goalFirst) _buildReadingGoal(context, stats, year),
            _buildDetails(context, stats, year),
          ] else if (of.hasBooks) ...[
            const SizedBox(height: 28),
            Text(LocaleKeys.add_books_and_come_back.tr(),
                style: DiaryText(context).meta),
          ],
        ],
      ),
    );
  }

  /// The first numbers of one kind, and the way to the others
  Widget _summary(BuildContext context, StatsOf of, Widget figures) =>
      SelectionContainer.disabled(
        child: GroupCard(
          onTap: () => Statistics.of.value = of,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(of.label, style: DiaryText(context).heading),
                ),
                Icon(Icons.chevron_right_rounded,
                    color: DiaryText(context).colors.onSurfaceVariant),
              ]),
              const SizedBox(height: 12),
              figures,
            ],
          ),
        ),
      );

  Widget _buildDetails(BuildContext context, StatsLoaded state, int? year) =>
      ValueListenableBuilder<bool>(
        valueListenable: Statistics.details,
        builder: (context, open, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectionContainer.disabled(
              child: Semantics(
                button: true,
                expanded: open,
                child: GroupCard(
                  onTap: () => Statistics.details.value = !open,
                  child: Row(children: [
                    Expanded(
                      child: Text(
                          (open ? LocaleKeys.stats_less : LocaleKeys.stats_more)
                              .tr(),
                          style: DiaryText(context).title),
                    ),
                    Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: DiaryText(context).colors.onSurfaceVariant),
                  ]),
                ),
              ),
            ),
            if (open) ...[
              _buildAverages(state, year),
              _buildRecords(state, year),
              _buildFinishedBooksByMonth(context, state, year),
              _buildFinishedPagesByMonth(context, state, year),
              if (year == null) ..._buildShelf(context, state),
              ..._buildTopCounts(context, state, year),
            ],
          ],
        ),
      );

  void _openMonth(BuildContext context, int? year, int month) {
    // checked in main.dart to have date symbols
    final locale = dateFormat.locale;
    final date = DateTime(year ?? 2000, month);
    final name = year != null
        ? DateFormat.yMMMM(locale).format(date)
        : DateFormat.MMMM(locale).format(date);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FinishedBooksScreen(
          title: LocaleKeys.finished_in_month.tr(args: [name]),
          year: year,
          month: month,
        ),
      ),
    );
  }

  void _openSimilarBooks(BuildContext context, SimiliarBooksScreen screen) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }

  // manga and the authors, publishers and tags read the most
  List<Widget> _buildTopCounts(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    final books = booksFinishedIn(state.finishedBooks, year: year);
    if (books.isEmpty) return const [];

    final manga = mangaCount(books);
    final authors = topCounts(books, (e) => [e.author]);
    final publishers = topCounts(books, (e) => [e.publisher]);
    // 完結 is only on one volume of a series
    final tags = topCounts(
      books,
      (e) => tagsOf(e)
          .where((t) => t != completedTag && t != wantTag && t != privateTag),
      // tags are opened by the exact name
      exact: true,
    );

    return [
      if (manga.key > 0)
        TopCounts(
          title: LocaleKeys.manga_and_other_books.tr(),
          ranked: false,
          counts: [
            MapEntry(LocaleKeys.manga.tr(), manga.key),
            MapEntry(LocaleKeys.other_books.tr(), manga.value),
          ],
        ),
      if (authors.isNotEmpty)
        TopCounts(
          title: LocaleKeys.top_authors.tr(),
          counts: authors,
          onTap: (name) => _openSimilarBooks(
            context,
            SimiliarBooksScreen(author: name),
          ),
        ),
      if (publishers.isNotEmpty)
        TopCounts(
          title: LocaleKeys.top_publishers.tr(),
          counts: publishers,
          onTap: (name) => _openSimilarBooks(
            context,
            SimiliarBooksScreen(publisher: name),
          ),
        ),
      if (tags.isNotEmpty)
        TopCounts(
          title: LocaleKeys.top_tags.tr(),
          counts: tags,
          onTap: (name) => _openSimilarBooks(
            context,
            SimiliarBooksScreen(tag: name),
          ),
        ),
    ];
  }

  bool _hasGoal(ChallengeState state) {
    final saved = state is SetChallengeState ? state.yearlyChallenges : null;
    return saved != null &&
        _parseYearlyChallenges(saved).any((e) =>
            e.year == DateTime.now().year &&
            ((e.books ?? 0) > 0 || (e.pages ?? 0) > 0));
  }

  Widget _buildReadingGoal(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    final currentYear = DateTime.now().year;
    final goalYear = year ?? currentYear;

    int sumForYear(List<BookReadStat> stats) {
      final statsForYear = stats.where((element) => element.year == goalYear);

      return statsForYear.isNotEmpty
          ? statsForYear.first.values.reduce((a, b) => a + b)
          : 0;
    }

    final onSharePressed = state.years.contains(goalYear)
        ? () => _openYearSummary(context, state, goalYear)
        : null;

    return BlocBuilder<ChallengeBloc, ChallengeState>(
      builder: (context, challengeState) {
        YearlyChallenge? challenge;
        if (challengeState is SetChallengeState &&
            challengeState.yearlyChallenges != null) {
          final yearlyChallenges = _parseYearlyChallenges(
            challengeState.yearlyChallenges!,
          );

          for (var yearlyChallenge in yearlyChallenges) {
            if (yearlyChallenge.year == goalYear) {
              challenge = yearlyChallenge;
              break;
            }
          }
        }

        // targets of 0 can come from old backups and mean no goal
        final booksTarget =
            (challenge?.books ?? 0) > 0 ? challenge!.books : null;
        final pagesTarget =
            (challenge?.pages ?? 0) > 0 ? challenge!.pages : null;
        final hasGoal = booksTarget != null || pagesTarget != null;

        final card = ReadingGoalCard(
          // keeps the editor state separate for every year tab
          key: ValueKey('reading_goal_$goalYear'),
          year: goalYear,
          booksValue: sumForYear(state.finishedBooksByMonthAllTypes),
          pagesValue: sumForYear(state.finishedPagesByMonthAllTypes),
          booksTarget: booksTarget,
          pagesTarget: pagesTarget,
          setChallenge: widget.setChallenge,
          onSharePressed: onSharePressed,
          isCompact: !hasGoal && goalYear < currentYear,
        );

        // past years without a goal only get a small button to set it
        if (!hasGoal && goalYear < currentYear) {
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (onSharePressed != null)
                  FilledButton.tonalIcon(
                    onPressed: onSharePressed,
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: Text(LocaleKeys.share_year_in_books.tr()),
                  ),
                card,
              ],
            ),
          );
        }

        return card;
      },
    );
  }

  // the books by what is done with them, and those to read and read as
  // piles
  List<Widget> _buildShelf(BuildContext context, StatsLoaded state) {
    // wanted books aren't owned yet
    final toRead =
        state.forLaterBooks.where((e) => !hasTag(e, wantTag)).toList();
    final toReadPile = BookPile(toRead);
    final readPile = BookPile(state.finishedBooks);
    final days = daysToRead(toRead, state.finishedBooks, now: DateTime.now());

    String height(double cm) => cm.round() < 100
        ? '${cm.round()}cm'
        : '${(cm / 100).toStringAsFixed(cm < 1000 ? 1 : 0)}m';
    String size(BookPile pile) =>
        LocaleKeys.pile_size.tr(args: ['${pile.count}', height(pile.heightCm)]);
    String duration(int days) => days < 60
        ? LocaleKeys.pile_days.tr(args: ['$days'])
        : days < 730
            ? LocaleKeys.pile_months.tr(args: ['${(days / 30).round()}'])
            : LocaleKeys.pile_years.tr(args: ['${(days / 365).round()}']);

    return [
      StatSection(
        title: LocaleKeys.all_books_by_status.tr(),
        child: StatFigures(
          [
            // not the books read again, they're counted as in progress
            StatFigure(
              LocaleKeys.books_finished.tr(),
              _number(state.finishedBooks
                  .where((e) => e.status == BookStatus.read)
                  .length),
            ),
            StatFigure(
              LocaleKeys.books_in_progress.tr(),
              _number(state.inProgressBooks.length),
            ),
            StatFigure(
              LocaleKeys.books_for_later.tr(),
              _number(toRead.length),
            ),
            if (state.unfinishedBooks.isNotEmpty)
              StatFigure(
                LocaleKeys.books_unfinished.tr(),
                _number(state.unfinishedBooks.length),
              ),
          ],
          most: 4,
        ),
      ),
      // with the books read again, which are counted as in progress above
      StatSection(
        title: LocaleKeys.book_piles.tr(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildPile(
                    context,
                    LocaleKeys.books_for_later.tr(),
                    size(toReadPile),
                    toReadPile.heightCm,
                    readPile.heightCm,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildPile(
                    context,
                    LocaleKeys.books_finished.tr(),
                    size(readPile),
                    readPile.heightCm,
                    toReadPile.heightCm,
                  ),
                ),
              ],
            ),
            if (days != null) ...[
              const SizedBox(height: 12),
              Text(
                LocaleKeys.pile_forecast.tr(args: [duration(days)]),
                style: DiaryText(context).meta,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  // a bar as high as the pile, next to the other pile
  Widget _buildPile(
    BuildContext context,
    String title,
    String size,
    double heightCm,
    double otherHeightCm,
  ) {
    const maxBar = 96.0;
    final highest = heightCm > otherHeightCm ? heightCm : otherHeightCm;
    final bar = highest > 0 ? maxBar * heightCm / highest : 0.0;
    final style = DiaryText(context);

    return Column(
      children: [
        SizedBox(
          height: maxBar,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 24,
              height: bar < 2 && heightCm > 0 ? 2 : bar,
              decoration: BoxDecoration(
                color: style.colors.primary,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ),
          ),
        ),
        Container(height: 1, color: style.colors.outlineVariant),
        const SizedBox(height: 6),
        Text(title, style: style.caption, textAlign: TextAlign.center),
        Text(size, style: style.meta, textAlign: TextAlign.center),
      ],
    );
  }

  static String _number(int number) =>
      NumberFormat.decimalPattern(dateFormat.locale).format(number);

  /// The months of [year] (of all years when null), none read when absent
  static List<int> _months(List<BookReadStat> stats, int? year) {
    for (final stat in stats) {
      if (stat.year == year) return stat.values;
    }
    return List.filled(12, 0);
  }

  Widget _buildFinishedBooksByMonth(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    return _buildMonths(
      context,
      year,
      LocaleKeys.finished_books_by_month.tr(),
      beside: state.finishedPagesByMonthAllTypes,
      paperbacks: state.finishedBooksByMonthPaperbackBooks,
      hardcovers: state.finishedBooksByMonthHardcoverBooks,
      ebooks: state.finishedBooksByMonthEbooks,
      audiobooks: state.finishedBooksByMonthAudiobooks,
      valueText: (number) => LocaleKeys.series_books_count.tr(args: [number]),
    );
  }

  Widget _buildFinishedPagesByMonth(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    return _buildMonths(
      context,
      year,
      LocaleKeys.finished_pages_by_month.tr(),
      beside: state.finishedBooksByMonthAllTypes,
      paperbacks: state.finishedPagesByMonthPaperbackBooks,
      hardcovers: state.finishedPagesByMonthHardcoverBooks,
      ebooks: state.finishedPagesByMonthEbooks,
      audiobooks: state.finishedPagesByMonthAudiobooks,
      valueText: (number) => LocaleKeys.pages_short.tr(args: [number]),
    );
  }

  Widget _buildMonths(
    BuildContext context,
    int? year,
    String title, {
    required List<BookReadStat> beside,
    required List<BookReadStat> paperbacks,
    required List<BookReadStat> hardcovers,
    required List<BookReadStat> ebooks,
    required List<BookReadStat> audiobooks,
    required String Function(String number) valueText,
  }) {
    final soft = _months(paperbacks, year);
    final hard = _months(hardcovers, year);
    final paper = [for (var i = 0; i < 12; i++) soft[i] + hard[i]];
    final electronic = _months(ebooks, year);
    final audio = _months(audiobooks, year);
    if ([...paper, ...electronic, ...audio].every((e) => e == 0)) {
      return const SizedBox.shrink();
    }

    return StatSection(
      title: title,
      child: MonthChart(
        paper: paper,
        ebooks: electronic,
        audiobooks: audio,
        valueText: valueText,
        beside: _months(beside, year).reduce(max),
        onMonthTap: (month) => _openMonth(context, year, month),
      ),
    );
  }

  /// An average of [year], null for one of nothing
  static String? _average(List<BookYearlyStat> stats, int? year) {
    final value = _of(stats, year)?.value;
    return value == null || value.isEmpty || value == '0' ? null : value;
  }

  Widget _buildAverages(StatsLoaded state, int? year) {
    final pages = _average(state.averagePages, year);
    final time = _average(state.averageReadingTime, year);
    if (pages == null && time == null) return const SizedBox.shrink();
    return GroupCard(
      child: StatFigures([
        if (pages != null)
          StatFigure(
            LocaleKeys.average_pages.tr(),
            pages,
            unit: LocaleKeys.pages_lowercase.tr(),
          ),
        if (time != null)
          StatFigure(LocaleKeys.average_reading_time.tr(), time),
      ]),
    );
  }

  /// The numbers of [year] to see first
  Widget _buildFigures(StatsLoaded state, int? year) {
    int sum(List<BookReadStat> stats) =>
        _months(stats, year).fold(0, (a, b) => a + b);

    final books = year == null
        ? state.finishedBooksAll
        : sum(state.finishedBooksByMonthAllTypes);
    final pages = year == null
        ? state.finishedPagesAll
        : sum(state.finishedPagesByMonthAllTypes);
    final rating = _average(state.averageRating, year);

    return StatFigures([
      StatFigure(LocaleKeys.finished_books.tr(), _number(books)),
      StatFigure(LocaleKeys.finished_pages.tr(), _number(pages)),
      if (rating != null)
        StatFigure(LocaleKeys.average_rating.tr(), '★$rating'),
    ]);
  }

  static BookYearlyStat? _of(List<BookYearlyStat> stats, int? year) {
    for (final stat in stats) {
      if (stat.year == year) return stat;
    }
    return null;
  }

  /// The covers of the books that stand out in [year]
  Widget _buildRecords(StatsLoaded state, int? year) {
    final records = <BookRecord>[];
    void add(String label, List<BookYearlyStat> stats, {bool pages = false}) {
      final stat = _of(stats, year);
      final book = stat?.book;
      if (stat == null || book == null) return;
      final number = pages ? int.tryParse(stat.value) : null;
      // a book is there once, with all it is the most of
      var record = records.cast<BookRecord?>().firstWhere(
          (e) => e!.book.id != null && e.book.id == book.id,
          orElse: () => null);
      if (record == null) records.add(record = BookRecord(book));
      record.marks.add(MapEntry(
        label,
        number == null
            ? stat.value
            : LocaleKeys.pages_short.tr(args: [_number(number)]),
      ));
    }

    add(LocaleKeys.longest_book.tr(), state.longestBook, pages: true);
    add(LocaleKeys.shortest_book.tr(), state.shortestBook, pages: true);
    add(LocaleKeys.fastest_book.tr(), state.fastestBook);
    add(LocaleKeys.slowest_book.tr(), state.slowestBook);
    if (records.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: BookRecords(records, heroTag: 'stats-${year ?? 'all'}'),
    );
  }
}
