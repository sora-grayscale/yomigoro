import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/core/helpers/search_selection.dart';
import 'package:openreads/core/helpers/series_grouping.dart' show formatVolume;
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// A snapshot keeps the user's selection stable when another catalog replies.
class SearchBatchSheet extends StatefulWidget {
  const SearchBatchSheet({
    super.key,
    required this.books,
    required this.wanted,
    required this.save,
  });

  final List<NDLSearchResult> books;
  final bool wanted;
  final Future<List<Book>> Function(List<NDLSearchResult>, BookStatus) save;

  @override
  State<SearchBatchSheet> createState() => _SearchBatchSheetState();
}

class _SearchBatchSheetState extends State<SearchBatchSheet> {
  late final _selection = SearchSelection([
    for (final book in widget.books)
      parseSeriesInfo(
          title: book.title,
          subtitle: book.subtitle,
          author: book.authors.join(', ')),
  ]);
  Set<int> get _selected => _selection.selected;
  List<int> get _order => _selection.order;

  Widget _rangeMenu(List<int> group) => PopupMenuButton<int>(
        enabled: !_saving,
        tooltip: LocaleKeys.add_volumes_to.tr(),
        onSelected: (last) =>
            setState(() => _selection.chooseThrough(group, last)),
        itemBuilder: (_) => [
          for (var n = 0; n < group.length; n++)
            PopupMenuItem(
              value: n,
              child: Text(LocaleKeys.batch_through.tr(args: [
                formatVolume(_selection.series[group[n]].volume!),
                '${n + 1}'
              ])),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Wrap(alignment: WrapAlignment.center, children: [
            Text(LocaleKeys.add_volumes_to.tr(),
                style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            const Icon(Icons.arrow_drop_down_rounded),
          ]),
        ),
      );

  bool _saving = false;
  bool _failed = false;

  Future<void> _save(BookStatus status) async {
    if (_saving || _selected.isEmpty) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final selected = [
        for (final i in _order)
          if (_selected.contains(i)) widget.books[i],
      ];
      final saved = await widget.save(selected, status);
      if (mounted) Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _selected.length == widget.books.length;
    final disabled = _selected.isEmpty || _saving;
    final theme = Theme.of(context);
    return PopScope(
        canPop: !_saving,
        child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .9),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 0),
                    child: Row(children: [
                      Expanded(
                          child: Text(
                              LocaleKeys.batch_selected.tr(args: [
                                '${_selected.length}',
                                '${widget.books.length}'
                              ]),
                              style: theme.textTheme.titleMedium)),
                      IconButton(
                          tooltip: LocaleKeys.cancel.tr(),
                          onPressed:
                              _saving ? null : () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded)),
                    ])),
                const Divider(height: 1),
                Flexible(
                    child: ListView.builder(
                  shrinkWrap: _order.length < 6,
                  itemCount: _order.length + 1,
                  itemBuilder: (context, row) {
                    if (row == 0) {
                      return CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: all,
                        onChanged: _saving
                            ? null
                            : (value) => setState(() {
                                  _selected.clear();
                                  if (value == true) _selected.addAll(_order);
                                }),
                        title: Text(LocaleKeys.select_all.tr()),
                        subtitle: Text(LocaleKeys.batch_scope.tr(),
                            style: theme.textTheme.bodySmall),
                      );
                    }
                    final i = _order[row - 1];
                    final book = widget.books[i];
                    final selected = _selected.contains(i);
                    final tile = CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: selected,
                      tileColor: selected
                          ? theme.colorScheme.primary.withValues(alpha: .07)
                          : null,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() {
                                if (value == true) {
                                  _selected.add(i);
                                } else {
                                  _selected.remove(i);
                                }
                              }),
                      title: Text([book.title, book.subtitle]
                          .whereType<String>()
                          .join(' ')),
                      subtitle: Text([
                        book.authors.join(', '),
                        book.publisher,
                        book.publicationYear?.toString(),
                        book.isbn
                      ].whereType<String>().join(' · ')),
                    );
                    final group = _selection.groups[i];
                    if (group == null) return tile;
                    final showSeries = group.length != _order.length;
                    final showRange = _selection.canChooseThrough(group);
                    if (!showSeries && !showRange) return tile;
                    final checked = _selected.containsAll(group);
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(height: 1),
                          Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (showRange) _rangeMenu(group),
                                if (showSeries)
                                  TextButton.icon(
                                    icon: Icon(checked
                                        ? Icons.deselect_rounded
                                        : Icons.library_books_outlined),
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() =>
                                            _selection.toggleGroup(group)),
                                    label: Text((checked
                                            ? LocaleKeys.batch_series_clear
                                            : LocaleKeys.batch_series)
                                        .tr(args: ['${group.length}'])),
                                  ),
                              ]),
                          tile,
                        ]);
                  },
                )),
                const Divider(height: 1),
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
                      if (_failed)
                        Text(LocaleKeys.quick_add_failed.tr(),
                            style: TextStyle(color: theme.colorScheme.error)),
                      if (!widget.wanted)
                        Text(LocaleKeys.batch_read_note.tr(),
                            style: theme.textTheme.bodySmall),
                      if (_saving)
                        const LinearProgressIndicator()
                      else
                        Wrap(
                            spacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                  icon: Icon(widget.wanted
                                      ? Icons.favorite_border_rounded
                                      : Icons.bookmark_add_outlined),
                                  label: Text((widget.wanted
                                          ? LocaleKeys.add_to_wanted
                                          : LocaleKeys.add_to_pile)
                                      .tr()),
                                  onPressed: disabled
                                      ? null
                                      : () => _save(BookStatus.forLater)),
                              if (!widget.wanted)
                                FilledButton.tonalIcon(
                                    icon: const Icon(Icons.task_alt_rounded),
                                    label: Text(LocaleKeys.add_as_read.tr()),
                                    onPressed: disabled
                                        ? null
                                        : () => _save(BookStatus.read)),
                            ]),
                    ])),
              ]),
            )));
  }
}
