import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/next_to_read.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';

/// 「次に読むなら」 above the books not read yet: up to three of them, each
/// with why. Shown with a few books to choose from, and no filters.
class NextToReadHeader extends StatelessWidget {
  const NextToReadHeader({super.key});

  /// Fewer books than this are seen at a glance
  static const minBooks = 4;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: StreamBuilder<List<Book>>(
        stream: bookCubit.allBooks,
        // the books loaded, so that the list doesn't move down after
        initialData: bookCubit.allBooksNow,
        builder: (context, snapshot) {
          final all = snapshot.data;
          if (all == null || all.where(isToRead).length < minBooks) {
            return const SizedBox();
          }
          // today when it's built, not when the screen was opened
          final picks = nextToRead(all, now: DateTime.now());
          if (picks.isEmpty) return const SizedBox();
          return NextToReadPicks(picks: picks);
        },
      ),
    );
  }
}

/// The books to read next side by side
class NextToReadPicks extends StatelessWidget {
  const NextToReadPicks({super.key, required this.picks});

  final List<NextPick> picks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              LocaleKeys.next_to_read.tr(),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ),
          if (picks.length == 1)
            _Pick(pick: picks.single, theme: theme, wide: true)
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < picks.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _Pick(pick: picks[i], theme: theme),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick({required this.pick, required this.theme, this.wide = false});

  final bool wide;

  final NextPick pick;
  final ThemeData theme;

  String _reason() {
    final book = pick.book;
    switch (pick.reason) {
      case NextReason.continueSeries:
        final info = book.seriesInfo;
        if (info.volume == null) return LocaleKeys.next_in_series.tr();
        // 上・下 and 前編・後編 aren't numbers of volumes
        return info.kind == VolumeKind.number
            ? LocaleKeys.next_volume_of_series
                .tr(args: [formatVolume(info.volume!)])
            : LocaleKeys.next_named_volume.tr(args: [volumeLabel(info)]);
      case NextReason.waitingLong:
        final months = monthsWaited(book, DateTime.now());
        return months >= 12
            ? LocaleKeys.waiting_years.tr(args: ['${months ~/ 12}'])
            : LocaleKeys.waiting_months.tr(args: ['$months']);
      case NextReason.short:
        return LocaleKeys.short_book.tr(args: ['${book.pages}']);
    }
  }

  void _open(BuildContext context) {
    context.read<CurrentBookCubit>().setBook(pick.book);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookScreen(heroTag: 'next_${pick.book.id}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cover = pick.book.getCoverFile();
    final reason = _reason();
    final title = [pick.book.title, pick.book.subtitle]
        .whereType<String>()
        .join(' ')
        .trim();
    final thumbnail = SizedBox(
      width: 52,
      height: 78,
      child: cover != null
          ? Hero(
              tag: 'next_${pick.book.id}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.file(
                  cover,
                  fit: BoxFit.cover,
                  cacheWidth: 156,
                ),
              ),
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Icon(
                Icons.menu_book,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
    );
    return Material(
      color: theme.colorScheme.secondaryContainer.withAlpha(150),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Semantics(
            label: '$title, ${pick.book.author}, $reason',
            excludeSemantics: true,
            button: true,
            child: wide
                ? Row(children: [
                    thumbnail,
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(reason,
                              style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.bold)),
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          if (pick.book.author.isNotEmpty)
                            Text(pick.book.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall),
                        ])),
                    const Icon(Icons.chevron_right_rounded),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(child: thumbnail),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, height: 1.25),
                      ),
                      const Spacer(),
                      const SizedBox(height: 4),
                      Text(
                        reason,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
