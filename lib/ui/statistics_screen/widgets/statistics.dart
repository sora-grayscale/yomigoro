import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/ui/statistics_screen/widgets/reading_calendar_card.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/bloc/stats_bloc/stats_bloc.dart';
import 'package:openreads/main.dart';

import 'package:openreads/model/book_read_stat.dart';
import 'package:openreads/model/yearly_challenge.dart';
import 'package:openreads/ui/finished_books_screen/finished_books_screen.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';
import 'package:openreads/ui/statistics_screen/widgets/widgets.dart';
import 'package:openreads/ui/year_summary_screen/year_summary_screen.dart';

class Statistics extends StatelessWidget {
  final StatsLoaded state;
  final Function(
    int books,
    int pages,
    int year,
  ) setChallenge;

  const Statistics({
    super.key,
    required this.state,
    required this.setChallenge,
  });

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

  void _openYearSummary(BuildContext context, int year) {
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
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: state.years.length + 1,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TabBar(
                  tabAlignment: TabAlignment.start,
                  isScrollable: true,
                  tabs: _buildYearsTabBars(context, state.years),
                ),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: _buildYearsTabBarViews(context, state),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildYearsTabBars(BuildContext context, List<int> years) {
    final tabs = List<Widget>.empty(growable: true);

    tabs.add(Tab(
      child: Text(
        LocaleKeys.all_years.tr(),
      ),
    ));

    for (var year in years) {
      tabs.add(Tab(
        child: Text(
          '$year',
        ),
      ));
    }

    return tabs;
  }

  List<Widget> _buildYearsTabBarViews(
    BuildContext context,
    StatsLoaded state,
  ) {
    final tabs = List<Widget>.empty(growable: true);

    tabs.add(
      Tab(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                _buildReadingGoal(context, state, null),
                const ReadingCalendarCard(),
                _buildAllBooksStat(context),
                _buildBookPiles(context, state),
                _buildFinishedBooksByMonth(context, state, null),
                _buildFinishedPagesByMonth(context, state, null),
                _buildNumberOfFinishedBooks(context, state, null),
                _buildNumberOfFinishedPages(context, state, null),
                _buildAverageRating(context, state, null),
                _buildAveragePages(context, state, null),
                _buildAverageReadingTime(context, state, null),
                _buildLongestBook(context, state, null),
                _buildShortestBook(context, state, null),
                _buildFastestRead(context, state, null),
                _buildSlowestRead(context, state, null),
                ..._buildTopCounts(context, state, null),
                const SizedBox(height: 100)
              ],
            ),
          ),
        ),
      ),
    );

    for (var year in state.years) {
      tabs.add(Tab(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(10.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      _buildReadingGoal(context, state, year),
                      _buildFinishedBooksByMonth(context, state, year),
                      _buildFinishedPagesByMonth(context, state, year),
                      _buildNumberOfFinishedBooks(context, state, year),
                      _buildNumberOfFinishedPages(context, state, year),
                      _buildAverageRating(context, state, year),
                      _buildAveragePages(context, state, year),
                      _buildAverageReadingTime(context, state, year),
                      _buildLongestBook(context, state, year),
                      _buildShortestBook(context, state, year),
                      _buildFastestRead(context, state, year),
                      _buildSlowestRead(context, state, year),
                      ..._buildTopCounts(context, state, year),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ));
    }

    return tabs;
  }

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
        ? () => _openYearSummary(context, goalYear)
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
          setChallenge: setChallenge,
          onSharePressed: onSharePressed,
          isCompact: !hasGoal && goalYear < currentYear,
        );

        // past years without a goal only get a small button to set it
        if (!hasGoal && goalYear < currentYear) {
          return Column(
            children: [
              if (onSharePressed != null)
                ShareYearBox(onPressed: onSharePressed),
              card,
            ],
          );
        }

        return card;
      },
    );
  }

  // the books to read and the books read, as piles
  Widget _buildBookPiles(BuildContext context, StatsLoaded state) {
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

    final textTheme = Theme.of(context).textTheme;
    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              LocaleKeys.book_piles.tr(),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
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
              const SizedBox(height: 10),
              Text(
                LocaleKeys.pile_forecast.tr(args: [duration(days)]),
                style: textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // a bar as high as the pile, next to the other pile
  Widget _buildPile(
    BuildContext context,
    String title,
    String size,
    double heightCm,
    double otherHeightCm,
  ) {
    const maxBar = 120.0;
    final highest = heightCm > otherHeightCm ? heightCm : otherHeightCm;
    final bar = highest > 0 ? maxBar * heightCm / highest : 0.0;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        SizedBox(
          height: maxBar,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 36,
              height: bar < 2 && heightCm > 0 ? 2 : bar,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(size, textAlign: TextAlign.center),
      ],
    );
  }

  Widget _buildAllBooksStat(BuildContext context) {
    return BooksByStatus(
      title: LocaleKeys.all_books_by_status.tr(),
      list: [
        // not the books read again, they're counted as in progress
        state.finishedBooks.where((e) => e.status == BookStatus.read).length,
        state.inProgressBooks.length,
        // wanted books aren't owned yet
        state.forLaterBooks.where((e) => !hasTag(e, wantTag)).length,
        state.unfinishedBooks.length,
      ],
    );
  }

  Widget _buildFinishedBooksByMonth(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    final emptyList = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

    List<int> finishedBooksByMonthPaperbackBooks = emptyList;
    List<int> finishedBooksByMonthHardcoverBooks = emptyList;
    List<int> finishedBooksByMonthEbooks = emptyList;
    List<int> finishedBooksByMonthAudiobooks = emptyList;

    for (var bookReadStat in state.finishedBooksByMonthPaperbackBooks) {
      if (bookReadStat.year == year) {
        finishedBooksByMonthPaperbackBooks = bookReadStat.values;
      }
    }

    for (var bookReadStat in state.finishedBooksByMonthHardcoverBooks) {
      if (bookReadStat.year == year) {
        finishedBooksByMonthHardcoverBooks = bookReadStat.values;
      }
    }

    for (var bookReadStat in state.finishedBooksByMonthEbooks) {
      if (bookReadStat.year == year) {
        finishedBooksByMonthEbooks = bookReadStat.values;
      }
    }

    for (var bookReadStat in state.finishedBooksByMonthAudiobooks) {
      if (bookReadStat.year == year) {
        finishedBooksByMonthAudiobooks = bookReadStat.values;
      }
    }

    if (state.finishedBooksByMonthAllTypes.isEmpty) {
      return const SizedBox();
    }

    return ReadStatsByMonth(
      title: LocaleKeys.finished_books_by_month.tr(),
      onMonthTap: (month) => _openMonth(context, year, month),
      listPaperbackBooks: finishedBooksByMonthPaperbackBooks,
      listHardcoverBooks: finishedBooksByMonthHardcoverBooks,
      listEbooks: finishedBooksByMonthEbooks,
      listAudiobooks: finishedBooksByMonthAudiobooks,
      theme: Theme.of(context),
    );
  }

  Widget _buildFinishedPagesByMonth(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    final emptyList = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

    List<int> finishedPagesByMonthPaperbackBooks = emptyList;
    List<int> finishedPagesByMonthHardcoverBooks = emptyList;
    List<int> finishedPagesByMonthEbooks = emptyList;
    List<int> finishedPagesByMonthAudiobooks = emptyList;

    for (var bookReadStat in state.finishedPagesByMonthPaperbackBooks) {
      if (bookReadStat.year == year) {
        finishedPagesByMonthPaperbackBooks = bookReadStat.values;
      }
    }
    for (var bookReadStat in state.finishedPagesByMonthHardcoverBooks) {
      if (bookReadStat.year == year) {
        finishedPagesByMonthHardcoverBooks = bookReadStat.values;
      }
    }
    for (var bookReadStat in state.finishedPagesByMonthEbooks) {
      if (bookReadStat.year == year) {
        finishedPagesByMonthEbooks = bookReadStat.values;
      }
    }
    for (var bookReadStat in state.finishedPagesByMonthAudiobooks) {
      if (bookReadStat.year == year) {
        finishedPagesByMonthAudiobooks = bookReadStat.values;
      }
    }

    if (state.finishedPagesByMonthAllTypes.isEmpty) {
      return const SizedBox();
    }

    return ReadStatsByMonth(
      title: LocaleKeys.finished_pages_by_month.tr(),
      onMonthTap: (month) => _openMonth(context, year, month),
      listPaperbackBooks: finishedPagesByMonthPaperbackBooks,
      listHardcoverBooks: finishedPagesByMonthHardcoverBooks,
      listEbooks: finishedPagesByMonthEbooks,
      listAudiobooks: finishedPagesByMonthAudiobooks,
      theme: Theme.of(context),
    );
  }

  Widget _buildNumberOfFinishedBooks(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    if (year == null) {
      return ReadStats(
        title: LocaleKeys.finished_books.tr(),
        value: state.finishedBooksAll.toString(),
      );
    }

    for (var bookReadStat in state.finishedBooksByMonthAllTypes) {
      if (bookReadStat.year == year) {
        return ReadStats(
          title: LocaleKeys.finished_books.tr(),
          value: bookReadStat.values.reduce((a, b) => a + b).toString(),
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildNumberOfFinishedPages(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    if (year == null) {
      return ReadStats(
        title: LocaleKeys.finished_pages.tr(),
        value: state.finishedPagesAll.toString(),
      );
    }

    for (var bookReadStat in state.finishedPagesByMonthAllTypes) {
      if (bookReadStat.year == year) {
        return ReadStats(
          title: LocaleKeys.finished_pages.tr(),
          value: bookReadStat.values.reduce((a, b) => a + b).toString(),
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildAverageRating(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.averageRating) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.average_rating.tr(),
          value: bookYearlyStat.value,
          iconData: Icons.star_rounded,
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildAveragePages(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.averagePages) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.average_pages.tr(),
          value: (bookYearlyStat.value != '')
              ? '${bookYearlyStat.value} ${LocaleKeys.pages_lowercase.tr()}'
              : '0',
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildAverageReadingTime(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.averageReadingTime) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.average_reading_time.tr(),
          value: (bookYearlyStat.value != '') ? bookYearlyStat.value : '0',
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildLongestBook(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.longestBook) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.longest_book.tr(),
          value: bookYearlyStat.title.toString(),
          secondValue:
              '${bookYearlyStat.value} ${LocaleKeys.pages_lowercase.tr()}',
          book: bookYearlyStat.book,
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildShortestBook(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.shortestBook) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.shortest_book.tr(),
          value: bookYearlyStat.title.toString(),
          secondValue: (bookYearlyStat.value != '')
              ? '${bookYearlyStat.value} ${LocaleKeys.pages_lowercase.tr()}'
              : '',
          book: bookYearlyStat.book,
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildFastestRead(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.fastestBook) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.fastest_book.tr(),
          value: bookYearlyStat.title.toString(),
          secondValue: bookYearlyStat.value,
          book: bookYearlyStat.book,
        );
      }
    }

    return const SizedBox();
  }

  Widget _buildSlowestRead(
    BuildContext context,
    StatsLoaded state,
    int? year,
  ) {
    for (var bookYearlyStat in state.slowestBook) {
      if (bookYearlyStat.year == year) {
        return ReadStats(
          title: LocaleKeys.slowest_book.tr(),
          value: bookYearlyStat.title.toString(),
          secondValue: bookYearlyStat.value,
          book: bookYearlyStat.book,
        );
      }
    }

    return const SizedBox();
  }
}
