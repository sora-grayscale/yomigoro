import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/current_read.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/reading_moment.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/book_screen/widgets/page_dialog.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

/// A shortcut independent of which tab and filters are currently active.
class CurrentRead extends StatelessWidget {
  const CurrentRead({super.key});

  @override
  Widget build(BuildContext context) {
    final enabled =
        context.select((DisplayCubit cubit) => cubit.state.showCurrentRead);
    final selecting =
        context.select((SelectedBooksCubit cubit) => cubit.state.isNotEmpty);
    if (!enabled || selecting || MediaQuery.sizeOf(context).height < 480) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<List<Book>>(
      stream: bookCubit.inProgressBooks,
      builder: (context, snapshot) {
        final books = snapshot.data;
        if (books == null || books.isEmpty) return const SizedBox.shrink();
        return ValueListenableBuilder(
          valueListenable: ReadingLog.entries,
          builder: (context, log, _) {
            final book = currentRead(books, log,
                lastPageBookId: ReadingLog.lastPageBookId);
            if (book == null) return const SizedBox.shrink();
            return StreakBuilder(
                builder: (context, streak) => CurrentReadCard(
                      book: book,
                      streak: streak,
                      onOpen: () {
                        context.read<CurrentBookCubit>().setBook(book);
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) =>
                              BookScreen(heroTag: 'current_read_${book.id}'),
                        ));
                      },
                      onSave: (page) => recordPage(context, book, page),
                    ));
          },
        );
      },
    );
  }
}

int _pageOf(Book book) {
  final progress = readingProgress(book);
  return progress == null
      ? (book.currentPage ?? 0)
      : (book.pages! * progress).round();
}

/// Asks the page [book] is at now and saves it
Future<void> askCurrentPage(BuildContext context, Book book,
    {required Future<void> Function(int page) onSave}) async {
  final page = await askPage(context,
      title: LocaleKeys.page_now.tr(),
      current: _pageOf(book),
      total: (book.pages ?? 0) > 0 ? book.pages : null);
  if (page == null || !context.mounted || book.currentPage == page) return;
  try {
    await onSave(page);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocaleKeys.internal_error.tr())));
    }
  }
}

class CurrentReadCard extends StatelessWidget {
  const CurrentReadCard(
      {super.key,
      required this.book,
      required this.onOpen,
      required this.onSave,
      this.streak});

  final Book book;

  /// Told from its second day
  final ReadingStreak? streak;
  final VoidCallback onOpen;
  final Future<void> Function(int page) onSave;

  /// What was read today, or that nothing was yet
  String _today() {
    if (!streak!.readToday) return LocaleKeys.today_not_yet.tr();
    final pages = pagesReadOn(ReadingLog.entries.value, streak!.today);
    return pages > 0
        ? LocaleKeys.today_pages.tr(args: ['$pages'])
        : LocaleKeys.today_recorded.tr();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = (book.pages ?? 0) > 0 ? book.pages : null;
    final progress = readingProgress(book);
    final current = _pageOf(book);
    // when it would be done says more than the bar's share again
    final done = expectedFinish(book, ReadingLog.entries.value, DateTime.now());
    final title = [book.title, book.subtitle].whereType<String>().join(' ');
    final label = book.currentPage == null
        ? LocaleKeys.page_now.tr()
        : total == null
            ? LocaleKeys.page_at.tr(args: ['$current'])
            : LocaleKeys.page_of.tr(args: ['$current', '$total']);
    final style = DiaryText(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(diaryCoverRadius),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: SizedBox(
                  width: 80,
                  height: 120,
                  child: ExcludeSemantics(
                      child: BookCover(
                          book: book,
                          heroTag: 'current_read_${book.id}',
                          cacheWidth: 260))),
            ),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (streak != null && streak!.days >= 2) ...[
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StreakLine(
                        streak!,
                        onTap: () => showStreakSheet(
                            context, bookCubit.allBooksNow ?? [book]),
                      ),
                      Text(_today(), style: style.meta),
                    ],
                  ),
                  const SizedBox(height: 2),
                ],
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontSize: 18, fontWeight: FontWeight.w700)),
                if (!large && book.author.isNotEmpty)
                  Text(book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.meta),
                const SizedBox(height: 8),
                if (progress != null) ...[
                  LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                      backgroundColor: colors.surfaceContainerHighest),
                  const SizedBox(height: 4),
                ],
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                        [
                          label,
                          if (done != null)
                            LocaleKeys.finish_about.tr(args: [
                              DateFormat.MMMd(Localizations.localeOf(context)
                                      .toString())
                                  .format(done)
                            ])
                          else if (progress != null)
                            '${(progress * 100).round()}%',
                        ].join(' · '),
                        style: style.meta),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () =>
                          askCurrentPage(context, book, onSave: onSave),
                      child: Text(LocaleKeys.diary_record.tr()),
                    ),
                  ],
                ),
              ],
            )),
          ]),
        ),
      ),
    );
  }
}
