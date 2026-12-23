import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';

String cardBookTitle(CardBook book) => [book.title, book.subtitle]
    .whereType<String>()
    .where((e) => e.isNotEmpty)
    .join(' ');

/// The title of a recommendation, with the volume to begin a series with
String recommendationTitle(Recommendation recommendation) {
  final volume = recommendation.book.book.seriesInfo.volume;
  return recommendation.isSeries && volume != null
      ? LocaleKeys.recommend_series_from.tr(args: [
          recommendation.title,
          volume == volume.roundToDouble() ? '${volume.toInt()}' : '$volume',
        ])
      : recommendation.title;
}

String _progress(CardBook book) => '${book.currentPage} / ${book.pages}';

bool _hasProgress(CardBook book) =>
    book.currentPage != null && (book.pages ?? 0) > 0;

/// The books on a friend's card: what they read now, what they liked and I
/// don't have, and those they read as a wall of covers, by year. What a
/// cover says isn't told again by it.
class FriendBooks extends StatefulWidget {
  const FriendBooks({
    super.key,
    required this.name,
    required this.books,
    required this.recommendations,
    required this.library,
    required this.onAdd,
    required this.onHide,
    required this.onOpenMine,
    this.list = false,
  });

  final String name;
  final List<CardBook> books;

  /// Rows with all that is known, instead of a wall of covers
  final bool list;
  final List<Recommendation> recommendations;

  /// My books
  final List<Book> library;
  final ValueChanged<CardBook> onAdd;
  final ValueChanged<Recommendation> onHide;
  final ValueChanged<Book> onOpenMine;

  @override
  State<FriendBooks> createState() => _FriendBooksState();
}

class _Section {
  _Section(this.id, this.title, this.books, {required this.open});

  final String id;
  final String title;
  final List<CardBook> books;

  /// Until the user says otherwise
  final bool open;
}

class _FriendBooksState extends State<FriendBooks> {
  static const _reading = 3;

  // as the user left them
  final _open = <String, bool>{};
  bool _allReading = false;

  static DateTime? _date(CardBook book) => book.finishDate ?? book.startDate;

  // the latest first, those of no date last
  static int _byDate(CardBook a, CardBook b) =>
      (_date(b) ?? DateTime(0)).compareTo(_date(a) ?? DateTime(0));

  List<CardBook> _of(BookStatus status, {bool? wanted}) => [
        for (final book in widget.books)
          if (book.status == status &&
              (wanted == null || book.wanted == wanted))
            book,
      ]..sort(_byDate);

  List<_Section> _sections() {
    final read = _of(BookStatus.read);
    final years = <int?, List<CardBook>>{};
    for (final book in read) {
      (years[book.finishDate?.year] ??= []).add(book);
    }
    final finished = LocaleKeys.books_finished.tr();
    // of a few, the years would be more than the books
    final byYear = read.length >= 6 && years.length > 1;
    var index = 0;
    return [
      if (!byYear && read.isNotEmpty)
        _Section('read', finished, read, open: true)
      else if (byYear)
        for (final year in years.entries)
          _Section(
            'read ${year.key}',
            year.key == null
                ? '$finished ${LocaleKeys.diary_undated.tr()}'
                : '$finished ${diaryDateText(context, '${year.key}')}',
            year.value,
            open: index++ < 2,
          ),
      for (final rest in [
        _Section('later', LocaleKeys.books_for_later.tr(),
            _of(BookStatus.forLater, wanted: false),
            open: false),
        _Section('wanted', LocaleKeys.wanted_books.tr(),
            _of(BookStatus.forLater, wanted: true),
            open: false),
        _Section('unfinished', LocaleKeys.books_unfinished.tr(),
            _of(BookStatus.unfinished),
            open: false),
      ])
        if (rest.books.isNotEmpty) rest,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final covers = LibraryCovers(widget.library);
    final keys = libraryKeys(widget.library);
    final reading = _of(BookStatus.inProgress);
    final sections = _sections();
    // nothing else to see, so it isn't closed
    final alone = sections.length == 1 && reading.isEmpty;

    void open(CardBook book, [Recommendation? recommendation]) =>
        showFriendBook(
          context,
          name: widget.name,
          book: book,
          library: widget.library,
          recommendation: recommendation,
          onAdd: widget.onAdd,
          onHide: widget.onHide,
          onOpenMine: widget.onOpenMine,
        );

    return LayoutBuilder(
      builder: (context, box) => CustomScrollView(
        slivers: [
          if (reading.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _Heading(LocaleKeys.books_in_progress.tr()),
            ),
            SliverList(
              delegate: SliverChildListDelegate([
                for (final book
                    in _allReading ? reading : reading.take(_reading))
                  _BookRow(book: book, covers: covers, onTap: () => open(book)),
                if (!_allReading && reading.length > _reading)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: TextButton(
                        onPressed: () => setState(() => _allReading = true),
                        child: Text(LocaleKeys.friend_books_more
                            .tr(args: ['${reading.length - _reading}'])),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
          if (widget.recommendations.isNotEmpty) ...[
            SliverToBoxAdapter(
              child:
                  _Heading(LocaleKeys.recommended_by.tr(args: [widget.name])),
            ),
            SliverToBoxAdapter(
              child: RecommendationRow(
                recommendations: widget.recommendations,
                covers: covers,
                onOpen: (recommendation) =>
                    open(recommendation.book, recommendation),
              ),
            ),
          ],
          for (final section in sections) ...[
            SliverToBoxAdapter(
              child: _SectionHeading(
                section: section,
                open: alone || (_open[section.id] ?? section.open),
                covers: covers,
                onTap: alone
                    ? null
                    : () => setState(() => _open[section.id] =
                        !(_open[section.id] ?? section.open)),
              ),
            ),
            if (alone || (_open[section.id] ?? section.open))
              widget.list
                  ? _rows(section.books, covers, keys, open)
                  : _wall(section.books, covers, keys, box.maxWidth, open),
          ],
          if (widget.books.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  LocaleKeys.friend_no_books.tr(),
                  textAlign: TextAlign.center,
                  style: style.meta,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _rows(List<CardBook> books, LibraryCovers covers, Set<String> keys,
          ValueChanged<CardBook> open) =>
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: books.length,
          (context, index) => _BookRow(
            book: books[index],
            covers: covers,
            mine: matchKeys(books[index].book).any(keys.contains),
            onTap: () => open(books[index]),
          ),
        ),
      );

  Widget _wall(List<CardBook> books, LibraryCovers covers, Set<String> keys,
      double width, ValueChanged<CardBook> open) {
    const gap = 8.0;
    final across = max(3, (width - 32 + gap) ~/ (120 + gap));
    final cover = (width - 32 - gap * (across - 1)) / across;
    final rated = books.any((e) => e.rating != null || e.favourite);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: across,
          crossAxisSpacing: gap,
          mainAxisSpacing: 12,
          mainAxisExtent: cover * 1.5 +
              (rated ? 4 + MediaQuery.textScalerOf(context).scale(18) : 0),
        ),
        delegate: SliverChildBuilderDelegate(
          childCount: books.length,
          (context, index) {
            final book = books[index];
            return _Cover(
              book: book,
              title: cardBookTitle(book),
              covers: covers,
              width: cover,
              mine: matchKeys(book.book).any(keys.contains),
              onTap: () => open(book),
            );
          },
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Semantics(
          header: true,
          child: Text(text, style: DiaryText(context).title),
        ),
      );
}

/// The heading of books that are closed and opened by it, with how many
/// they are and the first of them while closed
class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.section,
    required this.open,
    required this.covers,
    required this.onTap,
  });

  final _Section section;
  final bool open;
  final LibraryCovers covers;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Semantics(
      header: true,
      expanded: onTap == null ? null : open,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, open ? 20 : 12, 16, open ? 8 : 12),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(section.title, style: style.title),
                    Text(
                      LocaleKeys.friend_section_count
                          .tr(args: ['${section.books.length}']),
                      style: style.meta,
                    ),
                  ],
                ),
              ),
              if (!open)
                for (final book in section.books.take(3))
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child:
                        FriendBookJacket(book: book, covers: covers, width: 28),
                  ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(
                  open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  color: style.colors.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A book and all that is known of it: of one being read how far they are,
/// of the others what they thought and when
class _BookRow extends StatelessWidget {
  const _BookRow(
      {required this.book,
      required this.covers,
      required this.onTap,
      this.mine = false});

  final CardBook book;
  final LibraryCovers covers;
  final VoidCallback onTap;

  /// On my shelf too
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final date = book.finishDate;
    final said = [
      if ((book.rating ?? 0) > 0) ratingText(book.rating!),
      if (book.favourite) '♥',
    ].join(' ');
    final rest = [
      if (date != null)
        diaryDateText(context, date.toIso8601String().substring(0, 10)),
      if (mine) LocaleKeys.friend_shelf_owned.tr(),
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            FriendBookJacket(book: book, covers: covers, width: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cardBookTitle(book),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style.title,
                  ),
                  if (book.author.isNotEmpty)
                    Text(
                      book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.meta,
                    ),
                  if (said.isNotEmpty || rest.isNotEmpty)
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: said, style: style.accent),
                        if (said.isNotEmpty && rest.isNotEmpty)
                          const TextSpan(text: ' · '),
                        TextSpan(text: rest),
                      ]),
                      style: style.meta,
                    ),
                  if (book.status == BookStatus.inProgress &&
                      _hasProgress(book)) ...[
                    const SizedBox(height: 8),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value:
                            (book.currentPage! / book.pages!).clamp(0.0, 1.0),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(_progress(book), style: style.meta),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A cover to press, with what they thought of it under it
class _Cover extends StatelessWidget {
  const _Cover({
    super.key,
    required this.book,
    required this.title,
    required this.covers,
    required this.width,
    required this.onTap,
    this.mine = false,
    this.from = '',
    this.rating,
  });

  final CardBook book;
  final String title;
  final LibraryCovers covers;
  final double width;
  final VoidCallback onTap;

  /// On my shelf too, marked at the corner
  final bool mine;

  /// Who liked it, where it may be more than one
  final String from;

  /// When it's not of the book alone
  final int? rating;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final rated = rating ?? book.rating ?? 0;
    final line = [
      if (rated > 0) ratingText(rated),
      if (book.favourite) '♥',
    ].join(' ');
    return Semantics(
      container: true,
      button: true,
      label: [
        title,
        if (book.author.isNotEmpty) book.author,
        if (line.isNotEmpty) line,
        if (from.isNotEmpty) from,
        if (mine) LocaleKeys.friend_shelf_owned.tr(),
      ].join('、'),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  FriendBookJacket(book: book, covers: covers, width: width),
                  if (mine)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Color(0xB3000000),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_rounded,
                            size: 14, color: Colors.white),
                      ),
                    ),
                ],
              ),
              if (line.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(line, maxLines: 1, style: style.accent),
              ],
              if (from.isNotEmpty)
                Text(
                  from,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.meta,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Books friends liked that I don't have, side by side. Adding one is in
/// what a press opens, so the covers are what is seen.
class RecommendationRow extends StatelessWidget {
  const RecommendationRow({
    super.key,
    required this.recommendations,
    required this.covers,
    required this.onOpen,
    this.named = false,
  });

  final List<Recommendation> recommendations;
  final LibraryCovers covers;
  final ValueChanged<Recommendation> onOpen;

  /// Whether who liked it is told, where they aren't all of one friend
  final bool named;

  static const _width = 96.0;

  @override
  Widget build(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(18);
    return SizedBox(
      height: _width * 1.5 + 4 + line * (named ? 2 : 1),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: recommendations.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final recommendation = recommendations[index];
          return _Cover(
            key: ValueKey(recommendation.keys.join('\n')),
            book: recommendation.book,
            title: recommendationTitle(recommendation),
            covers: covers,
            width: _width,
            rating: recommendation.rating,
            from: named ? recommendation.from.join('・') : '',
            onTap: () => onOpen(recommendation),
          );
        },
      ),
    );
  }
}

/// The book of mine that is this one: of the same edition if I have it
Book? _mine(CardBook book, List<Book> library) {
  final keys = matchKeys(book.book);
  Book? found;
  for (final each in library) {
    if (each.deleted) continue;
    final shared = matchKeys(each).where(keys.contains);
    if (shared.any((key) => key.startsWith('isbn:'))) return each;
    if (shared.isNotEmpty) found ??= each;
  }
  return found;
}

/// A friend's book: what they thought of it, and a way to want it or to
/// open mine
Future<void> showFriendBook(
  BuildContext context, {
  required String name,
  required CardBook book,
  required List<Book> library,
  LibraryCovers? covers,
  required ValueChanged<CardBook> onAdd,
  Recommendation? recommendation,
  ValueChanged<Recommendation>? onHide,
  ValueChanged<Book>? onOpenMine,
}) {
  final mine = _mine(book, library);

  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      final style = DiaryText(sheet);
      final rating = recommendation?.rating ?? book.rating ?? 0;
      // the stars are of the volume they liked most, not of the one shown
      final whole = recommendation?.isSeries ?? false;
      final date = whole ? null : book.finishDate;
      final details = [
        name,
        if (rating > 0) ratingText(rating),
        if (book.favourite && !whole) '♥',
        if (book.status == BookStatus.read && date != null)
          diaryDateText(sheet, DateFormat('yyyy-MM-dd', 'en').format(date)),
        if (book.finishCount > 1 && !whole)
          LocaleKeys.diary_times.tr(args: ['${book.finishCount}']),
        if (book.status == BookStatus.inProgress && _hasProgress(book))
          _progress(book),
      ].where((e) => e.isNotEmpty).join(' · ');

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FriendBookJacket(
                    book: book,
                    covers: covers ?? LibraryCovers(library),
                    width: 96),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recommendation == null
                            ? cardBookTitle(book)
                            : recommendationTitle(recommendation),
                        style: style.heading,
                      ),
                      if (book.author.isNotEmpty)
                        Text(book.author, style: style.meta),
                      const SizedBox(height: 12),
                      Text(details, style: style.caption),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (mine == null)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  onAdd(book);
                },
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(LocaleKeys.add_to_wanted.tr()),
              )
            else if (mine.id != null && onOpenMine != null)
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(sheet);
                  onOpenMine(mine);
                },
                icon: const Icon(Icons.check_rounded),
                label: Text(LocaleKeys.friend_book_open_mine.tr()),
              ),
            if (recommendation != null && onHide != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  onHide(recommendation);
                },
                child: Text(LocaleKeys.not_interested.tr()),
              ),
          ],
        ),
      );
    },
  );
}
