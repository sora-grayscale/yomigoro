import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/reading_calendar.dart';
import 'package:openreads/core/helpers/reading_moment.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/common/finish_book.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

/// Saves the page [book] is at and tells what it came to: the first record
/// of a day more than the later ones. Never throws, a page that couldn't be
/// saved is told of, and false returned. On the last page finishing the
/// book is offered, by [onFinish] or from where it isn't open.
Future<bool> recordPage(BuildContext context, Book book, int page,
    {VoidCallback? onFinish}) async {
  // the row or the sheet recorded from can be gone by then
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final locale = Localizations.localeOf(context).toString();
  final now = DateTime.now();
  final before = streakNow(now);
  final Book saved;
  try {
    saved = await ReadingLog.savePage(book, page, now: now);
  } catch (_) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(LocaleKeys.internal_error.tr())));
    return false;
  }
  messenger.hideCurrentSnackBar();
  final total = book.pages ?? 0;
  final id = book.id;
  if (total > 0 &&
      page >= total &&
      book.status == BookStatus.inProgress &&
      (onFinish != null || id != null)) {
    messenger.showSnackBar(SnackBar(
      // the action is offered for a while, not until it's swiped away
      persist: false,
      duration: const Duration(seconds: 6),
      content: Text(LocaleKeys.at_last_page.tr()),
      action: SnackBarAction(
        label: LocaleKeys.finish_reading.tr(),
        onPressed: onFinish ??
            () {
              if (navigator.mounted) finishFromShelf(navigator.context, id!);
            },
      ),
    ));
    return true;
  }
  final pages = page - (book.currentPage ?? 0);
  // moved back, to correct it or to read it again
  if (pages <= 0) return true;

  final streak = streakNow(now);
  final first = !before.readToday && streak.readToday;
  if (first) HapticFeedback.lightImpact();
  final finish = expectedFinish(saved, ReadingLog.entries.value, now);
  messenger.showSnackBar(SnackBar(
    duration: Duration(seconds: first ? 5 : 2),
    content: first
        ? ReadingMoment(
            streak: streak,
            pages: pages,
            left: (saved.pages ?? 0) - page,
            finish:
                finish == null ? null : DateFormat.MMMd(locale).format(finish),
          )
        : Text([
            LocaleKeys.pages_more.tr(args: ['$pages']),
            LocaleKeys.today_pages
                .tr(args: ['${pagesReadOn(ReadingLog.entries.value, now)}']),
          ].join(' · ')),
  ));
  return true;
}

/// The first record of a day: which day of the streak it is, the last
/// seven days with today filling, and how far it is to the end of the book
class ReadingMoment extends StatelessWidget {
  const ReadingMoment({
    super.key,
    required this.streak,
    required this.pages,
    required this.left,
    required this.finish,
  });

  final ReadingStreak streak;

  /// Read by this record
  final int pages;

  /// To the end of the book, 0 or less when not known
  final int left;

  /// The day it would be finished on, as text
  final String? finish;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    // on the bar, which is dark in the light theme
    final ink = colors.onInverseSurface;
    final signal = streakSignal(colors.brightness == Brightness.light
        ? const ColorScheme.dark()
        : const ColorScheme.light());
    final more = LocaleKeys.pages_more.tr(args: ['$pages']);
    final going = streak.days >= 2;
    final large = isStreakMilestone(streak.days);
    final line = [
      if (left > 0) LocaleKeys.pages_left.tr(args: ['$left']),
      if (finish != null) LocaleKeys.pace_finish.tr(args: [finish!]),
    ].join('\n');

    Widget dot(int ago) {
      final day = DateTime.utc(
          streak.today.year, streak.today.month, streak.today.day - ago);
      final size = ago == 0 ? 16.0 : 12.0;
      return Container(
        width: size,
        height: size,
        margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ink.withValues(alpha: ago > 0 && streak.read(day) ? 0.8 : 0.2),
        ),
        child: ago > 0
            ? null
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
                duration: AppMotion.long,
                curve: Curves.easeOutBack,
                builder: (context, t, child) =>
                    Transform.scale(scale: t, child: child),
                child: DecoratedBox(
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: signal),
                ),
              ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (going) ...[
              Icon(Icons.local_fire_department_rounded,
                  color: signal, size: large ? 36 : 24),
              Text(
                LocaleKeys.streak_day.tr(args: ['${streak.days}']),
                style: (large ? theme.headlineMedium : theme.titleLarge)
                    ?.copyWith(color: ink, fontWeight: FontWeight.w700),
              ),
              Text(more, style: theme.bodyMedium?.copyWith(color: ink)),
            ] else
              Text(more,
                  style: theme.titleLarge
                      ?.copyWith(color: ink, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(children: [for (var i = 6; i >= 0; i--) dot(i)]),
        ),
        if (line.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(line, style: theme.bodyMedium?.copyWith(color: ink)),
        ],
      ],
    );
  }
}
