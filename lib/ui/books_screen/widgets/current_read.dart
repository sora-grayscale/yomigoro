import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/current_read.dart';
import 'package:openreads/core/helpers/reading_stats.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/book_screen/widgets/page_dialog.dart';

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
            return CurrentReadCard(
              book: book,
              onOpen: () {
                context.read<CurrentBookCubit>().setBook(book);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      BookScreen(heroTag: 'current_read_${book.id}'),
                ));
              },
              onSave: (page) => ReadingLog.savePage(book, page),
            );
          },
        );
      },
    );
  }
}

class CurrentReadCard extends StatelessWidget {
  const CurrentReadCard(
      {super.key,
      required this.book,
      required this.onOpen,
      required this.onSave});

  final Book book;
  final VoidCallback onOpen;
  final Future<void> Function(int page) onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = (book.pages ?? 0) > 0 ? book.pages : null;
    final progress = readingProgress(book);
    final current = progress == null
        ? (book.currentPage ?? 0)
        : (total! * progress).round();
    final title = [book.title, book.subtitle].whereType<String>().join(' ');
    final label = book.currentPage == null
        ? LocaleKeys.page_now.tr()
        : total == null
            ? LocaleKeys.page_at.tr(args: ['$current'])
            : LocaleKeys.page_of.tr(args: ['$current', '$total']);
    final file = book.getCoverFile();
    final fallback = ColoredBox(
        color: colors.onPrimary.withValues(alpha: .12),
        child: Icon(Icons.auto_stories_rounded, color: colors.onPrimary));
    Future<void> edit() async {
      final page = await askPage(context,
          title: LocaleKeys.page_now.tr(), current: current, total: total);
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Material(
        color: colors.primary,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(children: [
              SizedBox(
                  width: 48,
                  height: 72,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: file == null
                        ? fallback
                        : Image.file(file,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            errorBuilder: (_, __, ___) => fallback),
                  )),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(LocaleKeys.books_in_progress.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onPrimary,
                                fontWeight: FontWeight.bold))),
                    if (progress != null)
                      Text('${(progress * 100).round()}%',
                          style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onPrimary,
                              fontWeight: FontWeight.bold)),
                  ]),
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.bold)),
                  if (progress != null) ...[
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                        value: progress,
                        borderRadius: BorderRadius.circular(6),
                        color: colors.onPrimary,
                        backgroundColor:
                            colors.onPrimary.withValues(alpha: .14)),
                    const SizedBox(height: 4),
                  ],
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.onPrimary)),
                ],
              )),
              const SizedBox(width: 4),
              IconButton.filled(
                style: IconButton.styleFrom(
                    backgroundColor: colors.onPrimary,
                    foregroundColor: colors.primary),
                tooltip: LocaleKeys.page_now.tr(),
                icon: const Icon(Icons.edit_rounded, size: 20),
                onPressed: edit,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
