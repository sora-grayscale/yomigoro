import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_event.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/common/choice_pill.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/display_screen/display_screen.dart';

/// How the shelf is shown: first what is the same for all of its tabs, then
/// the order and filters of the tab shown
void showSortSheet(BuildContext context) {
  FocusManager.instance.primaryFocus?.unfocus();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const SortBottomSheet(),
  );
}

class SortBottomSheet extends StatefulWidget {
  const SortBottomSheet({super.key});

  @override
  State<SortBottomSheet> createState() => _SortBottomSheetState();
}

const _separator = '|||||';

List<SortType> _typesOf(ShelfTab tab) => [
      SortType.byTitle,
      SortType.byAuthor,
      if (tab == ShelfTab.read) SortType.byRating,
      if (tab == ShelfTab.read) SortType.byFinishDate,
      if (tab.status != BookStatus.forLater) SortType.byStartDate,
      SortType.byDateAdded,
      SortType.byDateModified,
      SortType.byPages,
      SortType.byPublisher,
      SortType.byPublicationYear,
    ];

String _typeText(SortType type) {
  switch (type) {
    case SortType.byTitle:
      return LocaleKeys.title.tr();
    case SortType.byAuthor:
      return LocaleKeys.author.tr();
    case SortType.byRating:
      return LocaleKeys.rating.tr();
    case SortType.byPages:
      return LocaleKeys.pages_uppercase.tr();
    case SortType.byStartDate:
      return LocaleKeys.start_date.tr();
    case SortType.byFinishDate:
      return LocaleKeys.finish_date.tr();
    case SortType.byPublisher:
      return LocaleKeys.publisher.tr();
    case SortType.byPublicationYear:
      return LocaleKeys.enter_publication_year.tr();
    case SortType.byDateAdded:
      return LocaleKeys.date_added.tr();
    case SortType.byDateModified:
      return LocaleKeys.date_modified.tr();
  }
}

/// What the order is called, e.g. 新しい順 and not an arrow
String _orderText(SortType type, bool isAsc) {
  switch (type) {
    case SortType.byTitle:
    case SortType.byAuthor:
    case SortType.byPublisher:
      return (isAsc ? LocaleKeys.order_a_z : LocaleKeys.order_z_a).tr();
    case SortType.byRating:
      return (isAsc ? LocaleKeys.order_low : LocaleKeys.order_high).tr();
    case SortType.byPages:
      return (isAsc ? LocaleKeys.order_few : LocaleKeys.order_many).tr();
    case SortType.byStartDate:
    case SortType.byFinishDate:
    case SortType.byPublicationYear:
    case SortType.byDateAdded:
    case SortType.byDateModified:
      return (isAsc ? LocaleKeys.order_old : LocaleKeys.order_new).tr();
  }
}

String _groupingText(BookGrouping grouping) {
  switch (grouping) {
    case BookGrouping.none:
      return LocaleKeys.grouping_none.tr();
    case BookGrouping.series:
      return LocaleKeys.grouping_series.tr();
    case BookGrouping.author:
      return LocaleKeys.grouping_author.tr();
  }
}

String _formatText(BookFormat? format) {
  switch (format) {
    case null:
      return LocaleKeys.diary_kind_all.tr();
    case BookFormat.paperback:
      return LocaleKeys.book_format_paperback_plural.tr();
    case BookFormat.hardcover:
      return LocaleKeys.book_format_hardcover_plural.tr();
    case BookFormat.ebook:
      return LocaleKeys.book_format_ebook_plural.tr();
    case BookFormat.audiobook:
      return LocaleKeys.book_format_audiobook_plural.tr();
  }
}

class _SortBottomSheetState extends State<SortBottomSheet> {
  final _tags = bookCubit.tags;
  final _years = bookCubit.finishedYears;

  // opened by itself only when some are on
  bool? _filtersOpen;

  @override
  Widget build(BuildContext context) {
    final tab = context
        .watch<BookListsOrderCubit>()
        .state
        .at(context.watch<BooksTabIndexCubit>().state);
    final bloc = sortBlocOf(context, tab, listen: true);
    final state = bloc.state;
    final display = context.watch<DisplayCubit>();
    final style = DiaryText(context);
    final open = _filtersOpen ??= state.hasFilters;

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Semantics(header: true, child: Text(text, style: style.title)),
        );
    Widget padded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20), child: child);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            padded(
                Text(LocaleKeys.display_all_shelves.tr(), style: style.title)),
            const SizedBox(height: 12),
            padded(_segments<bool>(
              values: const [false, true],
              selected: display.state.isGrid,
              text: (grid) =>
                  (grid ? LocaleKeys.display_covers : LocaleKeys.list).tr(),
              icon: (grid) =>
                  grid ? Icons.grid_view_rounded : Icons.view_agenda_outlined,
              onSelected: display.setGrid,
            )),
            const SizedBox(height: 16),
            padded(Text(LocaleKeys.group_books_by.tr(), style: style.meta)),
            const SizedBox(height: 6),
            padded(_segments<BookGrouping>(
              values: BookGrouping.values,
              selected: display.state.grouping ?? state.grouping,
              text: _groupingText,
              onSelected: display.setGrouping,
            )),
            if (tab == ShelfTab.wanted &&
                (display.state.grouping ?? state.grouping) ==
                    BookGrouping.series) ...[
              const SizedBox(height: 6),
              padded(Text(LocaleKeys.group_not_wanted.tr(), style: style.meta)),
            ],
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(LocaleKeys.display_more.tr()),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    DisplayScreen(library: bookCubit.allBooksNow ?? const []),
              )),
            ),
            const Divider(height: 1, indent: 20, endIndent: 20),
            heading(LocaleKeys.sort_of_tab.tr(args: [tab.title])),
            padded(Wrap(
              spacing: 8,
              children: [
                for (final type in _typesOf(tab))
                  ChoicePill(
                    label: _typeText(type),
                    selected: state.sortType == type,
                    onSelected: (_) => bloc.add(ChangeSortTypeEvent(type)),
                  ),
              ],
            )),
            const SizedBox(height: 8),
            padded(_segments<bool>(
              // what is looked for the most is first
              values: _textual(state.sortType)
                  ? const [true, false]
                  : const [false, true],
              selected: state.isAsc,
              text: (isAsc) => _orderText(state.sortType, isAsc),
              onSelected: (isAsc) {
                if (isAsc != state.isAsc) bloc.add(const ToggleOrderEvent());
              },
            )),
            // Japanese titles have none
            if (state.sortType == SortType.byTitle &&
                (state.ignoreArticles ||
                    Localizations.localeOf(context).languageCode != 'ja'))
              _switch(
                LocaleKeys.ignore_leading_articles.tr(),
                state.ignoreArticles,
                (value) => bloc.add(ChangeIgnoreArticlesEvent(value)),
              ),
            const SizedBox(height: 8),
            Semantics(
              expanded: open,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(LocaleKeys.filter_of_tab.tr(args: [tab.title])),
                subtitle: state.hasFilters
                    ? Text(LocaleKeys.filters_on.tr(), style: style.accent)
                    : null,
                trailing: Icon(open
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded),
                onTap: () => setState(() => _filtersOpen = !open),
              ),
            ),
            if (open) ..._filters(tab, bloc, state, padded, style),
          ],
        ),
      ),
    );
  }

  static bool _textual(SortType type) =>
      type == SortType.byTitle ||
      type == SortType.byAuthor ||
      type == SortType.byPublisher;

  List<Widget> _filters(
    ShelfTab tab,
    Bloc<SortEvent, SortState> bloc,
    SortState state,
    Widget Function(Widget child) padded,
    DiaryText style,
  ) {
    Widget group(String title, List<Widget> pills) => padded(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Text(title, style: style.meta),
            Wrap(spacing: 8, children: pills),
          ],
        ));

    return [
      if (state.hasFilters)
        padded(Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => clearFilters(bloc),
            child: Text(LocaleKeys.clear_filters.tr()),
          ),
        )),
      if (tab == ShelfTab.read)
        _switch(LocaleKeys.only_favourite.tr(), state.onlyFavourite,
            (value) => bloc.add(ChangeOnlyFavouriteEvent(value))),
      group(LocaleKeys.filter_by_book_format.tr(), [
        for (final format in [null, ...BookFormat.values])
          ChoicePill(
            label: _formatText(format),
            selected: state.bookType == format,
            onSelected: (_) => bloc.add(ChangeBookTypeEvent(format)),
          ),
      ]),
      if (tab == ShelfTab.read)
        StreamBuilder<List<int>>(
          stream: _years,
          builder: (context, snapshot) {
            final chosen = _split(state.years);
            final years = {
              for (final year in snapshot.data ?? const <int>[]) '$year',
              // one of no book any more is still a filter
              ...chosen,
            };
            if (years.isEmpty) return const SizedBox.shrink();
            return group(LocaleKeys.filter_by_finish_year.tr(), [
              for (final year in years)
                ChoicePill(
                  label: year,
                  selected: chosen.contains(year),
                  onSelected: (on) =>
                      bloc.add(ChangeYearsEvent(_joined(chosen, year, on))),
                ),
            ]);
          },
        ),
      StreamBuilder<List<String>>(
        stream: _tags,
        builder: (context, snapshot) {
          final chosen = _split(state.tags);
          final tags = {...?snapshot.data, ...chosen};
          if (tags.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              group(LocaleKeys.filter_by_tags.tr(), [
                for (final tag in tags)
                  ChoicePill(
                    label: tag,
                    selected: chosen.contains(tag),
                    onSelected: (on) =>
                        bloc.add(ChangeTagsEvent(_joined(chosen, tag, on))),
                  ),
              ]),
              // of no use until some are chosen
              if (chosen.isNotEmpty) ...[
                _switch(
                    LocaleKeys.only_books_with_all_tags.tr(),
                    state.filterTagsAsAnd,
                    (value) => bloc.add(ChangeFilterTagsAsAnd(value))),
                _switch(
                    LocaleKeys.filter_out_selected_tags.tr(),
                    state.filterOutTags,
                    (value) => bloc.add(ChangeFilterOutTags(value))),
              ],
            ],
          );
        },
      ),
    ];
  }

  static List<String> _split(String? joined) => [
        for (final each in joined?.split(_separator) ?? const <String>[])
          if (each.isNotEmpty) each,
      ];

  static String? _joined(List<String> chosen, String value, bool on) {
    final all = [
      for (final each in chosen)
        if (each != value) each,
      if (on) value,
    ];
    return all.isEmpty ? null : all.join(_separator);
  }

  Widget _switch(String text, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(text),
        value: value,
        onChanged: onChanged,
      );

  Widget _segments<T>({
    required List<T> values,
    required T selected,
    required String Function(T value) text,
    IconData Function(T value)? icon,
    required ValueChanged<T> onSelected,
  }) =>
      SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final value in values)
            ButtonSegment(
              value: value,
              icon: icon == null ? null : Icon(icon(value), size: 18),
              label: Text(text(value),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        selected: {selected},
        onSelectionChanged: (chosen) => onSelected(chosen.first),
      );
}
