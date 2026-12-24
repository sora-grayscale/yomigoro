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

/// The books on a friend's card: what they read now, those they liked best,
/// and those they read as a wall of covers, by year or by author. What a
/// cover says isn't told again by it.
class FriendBooks extends StatefulWidget {
  const FriendBooks({
    super.key,
    required this.name,
    required this.books,
    required this.library,
    required this.onAdd,
    required this.onOpenMine,
    this.list = false,
  });

  final String name;
  final List<CardBook> books;

  /// Rows with all that is known, instead of a wall of covers
  final bool list;

  /// My books
  final List<Book> library;
  final ValueChanged<CardBook> onAdd;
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
  // what is said of the liked ones is lost among as many as all of them
  static const _fewLiked = 3;
  static const _liked = 20;
  // of a few, the years would be more than the books
  static const _many = 6;

  // as the user left them
  final _open = <String, bool>{};
  bool _allReading = false;
  bool _byAuthor = false;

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

  /// The ones they liked best, the latest first among as many stars
  static List<CardSeries> _best(List<CardBook> read) {
    final liked = [
      for (final book in read)
        if ((book.rating ?? 0) >= 45 || book.favourite) book,
    ];
    final order = {for (var i = 0; i < liked.length; i++) liked[i]: i};
    liked.sort((a, b) {
      final byRating = (b.rating ?? 0).compareTo(a.rating ?? 0);
      return byRating != 0 ? byRating : order[a]!.compareTo(order[b]!);
    });
    return groupCardSeries(liked);
  }

  List<_Section> _years(List<CardBook> read) {
    final years = <int?, List<CardBook>>{};
    for (final book in read) {
      (years[book.finishDate?.year] ??= []).add(book);
    }
    if (years.length < 2 || read.length < _many) return const [];
    var index = 0;
    return [
      for (final year in years.entries)
        _Section(
          'read ${year.key}',
          diaryDateText(context, year.key == null ? '' : '${year.key}'),
          year.value,
          open: index++ < 2,
        ),
    ];
  }

  List<_Section> _rest() => [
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

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final covers = LibraryCovers(widget.library);
    final keys = libraryKeys(widget.library);
    final reading = _of(BookStatus.inProgress);
    final read = _of(BookStatus.read);
    final best = _best(read);
    final years = _years(read);
    final rest = _rest();
    // nothing else to see, so it isn't closed
    final alone = rest.length == 1 && reading.isEmpty && read.isEmpty;

    void openBook(CardBook book) => showFriendBook(
          context,
          name: widget.name,
          book: book,
          library: widget.library,
          onAdd: widget.onAdd,
          onOpenMine: widget.onOpenMine,
        );
    void open(CardSeries series) => series.isSeries
        ? showFriendSeries(context,
            series: series, covers: covers, keys: keys, onOpen: openBook)
        : openBook(series.first);

    return LayoutBuilder(
      builder: (context, box) {
        Widget books(List<CardBook> books) {
          final series = groupCardSeries(books);
          return widget.list
              ? _rows(series, covers, keys, open)
              : _wall(series, covers, keys, box.maxWidth, open);
        }

        List<Widget> folding(_Section section, {bool alone = false}) {
          final opened = alone || (_open[section.id] ?? section.open);
          return [
            SliverToBoxAdapter(
              child: _SectionHeading(
                section: section,
                open: opened,
                covers: covers,
                onTap: alone
                    ? null
                    : () => setState(() => _open[section.id] = !opened),
              ),
            ),
            if (opened) books(section.books),
          ];
        }

        return CustomScrollView(
          slivers: [
            if (reading.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: _Heading(LocaleKeys.books_in_progress.tr()),
              ),
              SliverList(
                delegate: SliverChildListDelegate([
                  for (final book
                      in _allReading ? reading : reading.take(_reading))
                    _BookRow(
                        series: CardSeries([book]),
                        covers: covers,
                        onTap: () => openBook(book)),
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
            if (read.length >= _many && best.length >= _fewLiked) ...[
              SliverToBoxAdapter(
                child: _Heading(LocaleKeys.friend_top_rated.tr()),
              ),
              SliverToBoxAdapter(
                child: _Strip(
                  series: best.take(_liked).toList(),
                  covers: covers,
                  keys: keys,
                  width: 96,
                  rated: true,
                  onOpen: open,
                ),
              ),
            ],
            if (read.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: _Heading(LocaleKeys.books_finished.tr(),
                    count: read.length),
              ),
              if (read.length >= _many)
                SliverToBoxAdapter(child: _orders(context)),
              if (_byAuthor && read.length >= _many)
                _authors(groupCardAuthors(read), covers, keys, open)
              else if (years.isEmpty)
                books(read)
              else
                for (final year in years) ...folding(year),
            ],
            for (final section in rest) ...folding(section, alone: alone),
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
        );
      },
    );
  }

  /// By year or by author
  Widget _orders(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Wrap(
          spacing: 8,
          children: [
            for (final byAuthor in [false, true])
              ChoiceChip(
                label: Text(
                    (byAuthor ? LocaleKeys.by_author : LocaleKeys.friend_newest)
                        .tr()),
                labelStyle: diaryChipText(context, byAuthor == _byAuthor),
                showCheckmark: false,
                selected: byAuthor == _byAuthor,
                onSelected: (_) => setState(() => _byAuthor = byAuthor),
              ),
          ],
        ),
      );

  Widget _authors(List<CardAuthor> authors, LibraryCovers covers,
          Set<String> keys, ValueChanged<CardSeries> open) =>
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: authors.length,
          (context, index) {
            final author = authors[index];
            final series = groupCardSeries(author.books);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Heading(
                  author.name.isEmpty ? LocaleKeys.no_author.tr() : author.name,
                  count: author.books.length,
                ),
                // a cover alone would leave the rest of the row empty
                if (widget.list || series.length == 1)
                  for (final each in series)
                    _BookRow(
                      series: each,
                      covers: covers,
                      withAuthor: false,
                      mine: _mineIn(each, keys),
                      onTap: () => open(each),
                    )
                else
                  _Strip(
                    series: series,
                    covers: covers,
                    keys: keys,
                    width: 72,
                    onOpen: open,
                  ),
              ],
            );
          },
        ),
      );

  Widget _rows(List<CardSeries> series, LibraryCovers covers, Set<String> keys,
          ValueChanged<CardSeries> open) =>
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: series.length,
          (context, index) => _BookRow(
            series: series[index],
            covers: covers,
            mine: _mineIn(series[index], keys),
            onTap: () => open(series[index]),
          ),
        ),
      );

  Widget _wall(List<CardSeries> books, LibraryCovers covers, Set<String> keys,
      double width, ValueChanged<CardSeries> open) {
    const gap = 8.0;
    final across = max(3, (width - 32 + gap) ~/ (120 + gap));
    final cover = (width - 32 - gap * (across - 1)) / across;
    final rated = books.any((e) => e.rating > 0 || e.favourite);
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
          (context, index) => _seriesCover(
            books[index],
            covers: covers,
            width: cover,
            mine: _mineIn(books[index], keys),
            onTap: () => open(books[index]),
          ),
        ),
      ),
    );
  }
}

/// Whether all of them are on my shelf
bool _mineIn(CardSeries series, Set<String> keys) =>
    series.books.every((e) => matchKeys(e.book).any(keys.contains));

/// The title, and of a series how many of it
String cardSeriesLabel(CardSeries series) => [
      series.isSeries ? series.title : cardBookTitle(series.first),
      if (series.isSeries)
        LocaleKeys.friend_section_count.tr(args: ['${series.books.length}']),
    ].join('、');

String _said(int rating, bool favourite) => [
      if (rating > 0) ratingText(rating),
      if (favourite) '♥',
    ].join(' ');

Widget _seriesCover(
  CardSeries series, {
  required LibraryCovers covers,
  required double width,
  required VoidCallback onTap,
  bool mine = false,
  bool rated = true,
}) =>
    FriendCover(
      cover: FriendBookJacket(
          book: series.first,
          covers: covers,
          width: width,
          marked: series.isSeries),
      label: [
        cardSeriesLabel(series),
        if (series.first.author.isNotEmpty) series.first.author,
        if (mine) LocaleKeys.friend_shelf_owned.tr(),
      ].join('、'),
      width: width,
      volumes: series.isSeries ? series.books.length : null,
      accent: rated ? _said(series.rating, series.favourite) : '',
      onTap: onTap,
    );

/// Covers side by side
class _Strip extends StatelessWidget {
  const _Strip({
    required this.series,
    required this.covers,
    required this.keys,
    required this.width,
    required this.onOpen,
    this.rated = false,
  });

  final List<CardSeries> series;
  final LibraryCovers covers;
  final Set<String> keys;
  final double width;

  /// With the stars under them
  final bool rated;
  final ValueChanged<CardSeries> onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: width * 1.5 +
            (rated ? 4 + MediaQuery.textScalerOf(context).scale(18) : 0),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: series.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) => _seriesCover(
            series[index],
            covers: covers,
            width: width,
            rated: rated,
            mine: _mineIn(series[index], keys),
            onTap: () => onOpen(series[index]),
          ),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.count});

  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Semantics(
        header: true,
        child: Text.rich(
            TextSpan(
              text: text,
              children: [
                if (count != null)
                  TextSpan(
                    text: '  '
                        '${LocaleKeys.friend_section_count.tr(args: [
                          '$count'
                        ])}',
                    style: style.meta,
                  ),
              ],
            ),
            style: style.title),
      ),
    );
  }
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(section.title, style: style.caption),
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

/// The volumes of a series on a friend's card, each to be opened
Future<void> showFriendSeries(
  BuildContext context, {
  required CardSeries series,
  required LibraryCovers covers,
  required Set<String> keys,
  required ValueChanged<CardBook> onOpen,
}) {
  final books = [...series.books]..sort((a, b) =>
      (a.book.seriesInfo.volume ?? 0).compareTo(b.book.seriesInfo.volume ?? 0));
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(series.title, style: DiaryText(sheet).heading),
        ),
        for (final book in books)
          _BookRow(
            series: CardSeries([book]),
            covers: covers,
            mine: matchKeys(book.book).any(keys.contains),
            onTap: () {
              Navigator.pop(sheet);
              onOpen(book);
            },
          ),
      ],
    ),
  );
}

/// A book and all that is known of it: of one being read how far they are,
/// of the others what they thought and when
class _BookRow extends StatelessWidget {
  const _BookRow(
      {required this.series,
      required this.covers,
      required this.onTap,
      this.mine = false,
      this.withAuthor = true});

  final CardSeries series;
  final LibraryCovers covers;
  final VoidCallback onTap;

  /// On my shelf too
  final bool mine;
  final bool withAuthor;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final book = series.first;
    final date = book.finishDate;
    final said = _said(series.rating, series.favourite);
    final rest = [
      if (series.isSeries)
        LocaleKeys.friend_section_count.tr(args: ['${series.books.length}']),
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
                    series.isSeries ? series.title : cardBookTitle(book),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style.title,
                  ),
                  if (withAuthor && book.author.isNotEmpty)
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

/// A cover to press, with a few words of it under it
class FriendCover extends StatelessWidget {
  const FriendCover({
    super.key,
    required this.cover,
    required this.label,
    required this.width,
    required this.onTap,
    this.volumes,
    this.accent = '',
    this.note = '',
    this.isNew = false,
  });

  final Widget cover;

  /// What the cover is of, for screen readers
  final String label;
  final double width;
  final VoidCallback onTap;

  /// How many of a series it stands for
  final int? volumes;

  /// What they thought of it
  final String accent;

  /// Something else to say, e.g. who liked it
  final String note;

  /// Not seen before
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Semantics(
      container: true,
      button: true,
      label: [
        if (isNew) LocaleKeys.friend_event_new.tr(),
        label,
        if (accent.isNotEmpty) accent,
        if (note.isNotEmpty) note,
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
                  cover,
                  if (volumes != null)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xB3000000),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$volumes',
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.3),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (accent.isNotEmpty || isNew) ...[
                const SizedBox(height: 4),
                Row(children: [
                  if (isNew)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: style.colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      accent.isNotEmpty ? accent : note,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: accent.isNotEmpty ? style.accent : style.meta,
                    ),
                  ),
                ]),
              ] else if (note.isNotEmpty)
                const SizedBox(height: 4),
              if (note.isNotEmpty && !(isNew && accent.isEmpty))
                Text(
                  note,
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
          return FriendCover(
            key: ValueKey(recommendation.keys.join('\n')),
            cover: FriendBookJacket(
                book: recommendation.book, covers: covers, width: _width),
            label: [
              recommendationTitle(recommendation),
              if (recommendation.book.author.isNotEmpty)
                recommendation.book.author,
            ].join('、'),
            width: _width,
            accent: _said(recommendation.rating, recommendation.book.favourite),
            note: named ? recommendation.from.join('・') : '',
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
