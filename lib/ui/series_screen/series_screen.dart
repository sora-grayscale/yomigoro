import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/series_screen/add_volumes_dialog.dart';
import 'package:openreads/ui/series_screen/series_name_dialog.dart';
import 'package:openreads/core/helpers/series_merge.dart';

/// The volumes of a series, with what's been read and what's missing
class SeriesScreen extends StatelessWidget {
  const SeriesScreen({
    super.key,
    required this.seriesKey,
    required this.title,
    this.status,
  });

  final String seriesKey;
  final String title;

  // the status of the tab it was opened from, whose volumes are listed
  final BookStatus? status;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: LocaleKeys.rename_series.tr(),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _rename(context),
          ),
        ],
      ),
      body: StreamBuilder<List<Book>>(
        stream: bookCubit.allBooks,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final books = snapshot.data!
              .where((e) => e.seriesInfo.seriesKey == seriesKey)
              .toList();
          // by volume first, the titles of volumes can be written
          // differently, e.g. "ソードアート・オンライン" and "ソードアートオンライン"
          final keys = titleSortKeys(books, false);
          books.sort((a, b) {
            final byVolume =
                (a.seriesInfo.volume ?? 0).compareTo(b.seriesInfo.volume ?? 0);
            return byVolume != 0 ? byVolume : keys[a]!.compareTo(keys[b]!);
          });

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildProgress(context, books),
              Expanded(child: _SeriesBooks(books: books, status: status)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProgress(BuildContext context, List<Book> books) {
    final progress = SeriesProgress(books);
    final count = books.length;
    final readUpTo = progress.readUpTo;
    final next = progress.next;

    final lines = [
      [
        LocaleKeys.series_books_count.tr(args: ['$count']),
        if (readUpTo != null)
          LocaleKeys.series_read_up_to.tr(args: [formatVolume(readUpTo)]),
        if (next != null)
          (progress.nextIsOwned
                  ? LocaleKeys.series_next_volume
                  : LocaleKeys.series_next_volume_not_owned)
              .tr(args: [formatVolume(next)]),
      ].join(' · '),
      if (progress.missing.isNotEmpty)
        LocaleKeys.series_missing_volumes
            .tr(args: [progress.missing.join(', ')]),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Text(line, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: Text(LocaleKeys.series_completed.tr()),
                selected: progress.completed,
                onSelected: (completed) => _setCompleted(books, completed),
              ),
              // only for numbered volumes, not for 上・下
              if (books.any((e) => e.seriesInfo.kind == VolumeKind.number))
                ActionChip(
                  avatar: const Icon(Icons.add),
                  label: Text(LocaleKeys.add_volumes.tr()),
                  onPressed: () => _addVolumes(context, books),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // also to merge with another series, by giving it that name
  Future<void> _rename(BuildContext context) async {
    final navigator = Navigator.of(context);
    final library = await bookCubit.allBooks.first;
    final books =
        library.where((e) => e.seriesInfo.seriesKey == seriesKey).toList();
    if (books.isEmpty || !context.mounted) return;

    final name = await showDialog<String>(
      context: context,
      builder: (context) => SeriesNameDialog(
        count: books.length,
        title: LocaleKeys.rename_series.tr(),
        initialName: title,
        suggestions: seriesNames(library),
      ),
    );
    if (name == null || name == title || !context.mounted) return;

    // the author is part of the series
    String? author = authorToAlign(name, books, library);
    if (author != null) {
      final align = await confirmAlignAuthors(context, author);
      if (align == null) return;
      if (!align) author = null;
    }

    final renamed = groupedIntoSeries(
      name,
      books,
      author: author,
      now: DateTime.now(),
    );
    try {
      await bookCubit.updateSeries(renamed, alignAuthors: author != null);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocaleKeys.internal_error.tr())),
        );
      }
      return;
    }

    // the screen is of the old series key
    if (renamed.first.seriesInfo.seriesKey != seriesKey && navigator.mounted) {
      navigator.pop();
    }
  }

  Future<void> _addVolumes(BuildContext context, List<Book> books) async {
    final messenger = ScaffoldMessenger.of(context);
    final added = await showDialog<List<Book>>(
      context: context,
      builder: (context) => AddVolumesDialog(seriesBooks: books),
    );
    if (added == null || added.isEmpty) return;

    final ids = await bookCubit.importAdditionalBooks(added);
    messenger.showSnackBar(SnackBar(
      content: Text(LocaleKeys.volumes_added.tr(args: ['${added.length}'])),
    ));
    unawaited(_fetchCovers(ids, added));
  }

  // the covers of the volumes found come after, one at a time: the shelf
  // shows the volumes at once and the cover servers get no burst
  Future<void> _fetchCovers(List<int> ids, List<Book> books) async {
    for (var i = 0; i < ids.length && i < books.length; i++) {
      final isbn = books[i].isbn;
      if (isbn == null) continue;
      await CoverFetcher.instance.fetch(ids[i], CoverFetcher.urlsForISBN(isbn));
    }
  }

  // kept as a tag on the newest volume, so it's in backups
  void _setCompleted(List<Book> books, bool completed) {
    if (books.isEmpty) return;

    final changed = completed
        ? [books.last]
        : books.where((e) => hasTag(e, completedTag)).toList();

    for (final book in changed) {
      final updated = book.copyWith(dateModified: DateTime.now());
      updated.tags = tagsWith(book, completedTag, added: completed);
      bookCubit.updateBook(updated);
    }
  }
}

/// The volumes of the series, only the ones of [status] unless all are
/// to be shown, e.g. the books to read when opened from 積読
class _SeriesBooks extends StatefulWidget {
  const _SeriesBooks({required this.books, required this.status});

  final List<Book> books;
  final BookStatus? status;

  @override
  State<_SeriesBooks> createState() => _SeriesBooksState();
}

class _SeriesBooksState extends State<_SeriesBooks> {
  bool _showAll = false;

  // as in the tab it was opened from, where wanted books aren't
  bool _isInList(Book book, BookStatus status) =>
      book.status == status &&
      (status != BookStatus.forLater || !hasTag(book, wantTag));

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final inList = status != null
        ? widget.books.where((e) => _isInList(e, status)).toList()
        : widget.books;
    // e.g. the last of them was finished here
    final canFilter = status != null && inList.isNotEmpty;
    final books = canFilter && !_showAll ? inList : widget.books;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canFilter && inList.length < widget.books.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: Text(
                  LocaleKeys.series_show_all
                      .tr(args: ['${widget.books.length}']),
                ),
                selected: _showAll,
                onSelected: (value) => setState(() => _showAll = value),
              ),
            ),
          ),
        Expanded(child: _buildBooks(books)),
      ],
    );
  }

  Widget _buildBooks(List<Book> books) {
    return BlocBuilder<DisplayCubit, DisplayState>(
      builder: (context, displayState) {
        if (displayState.type == DisplayType.grid ||
            displayState.type == DisplayType.detailedGrid) {
          return BooksGrid(
            books: books,
            listNumber: 7,
            allBooksCount: books.length,
            gridType: displayState.type,
            gridSize: displayState.gridSize,
            titleOverCover: displayState.showTitleOverCover,
            // the bar to act on selected books is only on the home screen
            enableSelection: false,
          );
        }

        return BooksList(books: books, listNumber: 7, enableSelection: false);
      },
    );
  }
}
