import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/new_volumes.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/core/helpers/series_volumes.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// The books NDL Search has of a series, null when it couldn't be reached
typedef VolumesLookup = Future<List<NDLSearchResult>?> Function(
    SeriesToCheck series);

/// Up to 300 books of the series: long series run to 100 volumes and more,
/// with new editions and guides among them
Future<List<NDLSearchResult>?> lookUpVolumes(SeriesToCheck series) =>
    NDLSearchService().searchSince(
      title: series.title,
      creator: series.author,
      maxPages: 3,
    );

/// Asks which volumes of the series to add, returns the books to add.
/// Meanwhile the volumes are looked up in NDL Search, so that the ones
/// found come with their ISBN and details, and get a cover.
class AddVolumesDialog extends StatefulWidget {
  const AddVolumesDialog({
    super.key,
    required this.seriesBooks,
    this.lookUp = lookUpVolumes,
  });

  final List<Book> seriesBooks;
  final VolumesLookup lookUp;

  @override
  State<AddVolumesDialog> createState() => _AddVolumesDialogState();
}

enum _Lookup { searching, found, notFound, failed }

class _AddVolumesDialogState extends State<AddVolumesDialog> {
  late final _from = TextEditingController(
    text: '${nextVolumeToAdd(widget.seriesBooks)}',
  );
  late final _to = TextEditingController(text: _from.text);
  var _status = BookStatus.forLater;
  var _wanted = true;

  var _lookup = _Lookup.searching;
  Map<double, NDLSearchResult> _found = const {};

  @override
  void initState() {
    super.initState();
    _lookUpVolumes();
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _lookUpVolumes() async {
    final series = seriesToLookUp(widget.seriesBooks);
    if (series == null) {
      setState(() => _lookup = _Lookup.notFound);
      return;
    }

    final results = await widget.lookUp(series);
    if (!mounted) return;
    setState(() {
      if (results == null) {
        _lookup = _Lookup.failed;
        return;
      }
      _found = findVolumesNumbered(series, results);
      _lookup = _found.isEmpty ? _Lookup.notFound : _Lookup.found;
    });
  }

  List<Book> get _books {
    final from = int.tryParse(_from.text);
    final to = int.tryParse(_to.text);
    if (from == null || to == null) return const [];

    return volumesToAdd(
      widget.seriesBooks,
      from: from,
      to: to,
      status: _status,
      wanted: _status == BookStatus.forLater && _wanted,
      now: DateTime.now(),
      found: _found,
    );
  }

  @override
  Widget build(BuildContext context) {
    final books = _books;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(LocaleKeys.add_volumes.tr()),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                    child: _buildNumber(_from, LocaleKeys.add_volumes_from)),
                const SizedBox(width: 16),
                Expanded(child: _buildNumber(_to, LocaleKeys.add_volumes_to)),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButton<BookStatus>(
              value: _status,
              isExpanded: true,
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
              items: [
                for (final status in BookStatus.values)
                  DropdownMenuItem(
                    value: status,
                    child: Text(_statusLabel(status)),
                  ),
              ],
            ),
            if (_status == BookStatus.forLater)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(LocaleKeys.wanted_book.tr()),
                value: _wanted,
                onChanged: (value) => setState(() => _wanted = value),
              ),
            const SizedBox(height: 8),
            _buildLookup(books, theme),
            if (books.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildVolumes(books, theme),
            ],
            const SizedBox(height: 8),
            Text(
              LocaleKeys.add_volumes_hint.tr(args: ['$maxVolumesAdded']),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        FilledButton(
          // the ISBNs are worth the moment's wait
          onPressed: books.isEmpty || _lookup == _Lookup.searching
              ? null
              : () => Navigator.of(context).pop(books),
          child: Text(LocaleKeys.add_books_count.tr(args: ['${books.length}'])),
        ),
      ],
    );
  }

  Widget _buildLookup(List<Book> books, ThemeData theme) {
    final style = theme.textTheme.bodySmall;
    switch (_lookup) {
      case _Lookup.searching:
        return Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(LocaleKeys.add_volumes_searching.tr(), style: style),
            ),
          ],
        );
      case _Lookup.found:
        final withISBN = books.where((e) => e.isbn != null).length;
        return Text(
          LocaleKeys.add_volumes_found
              .tr(args: ['$withISBN', '${books.length}']),
          style: style,
        );
      case _Lookup.notFound:
        return Text(LocaleKeys.add_volumes_not_found.tr(), style: style);
      case _Lookup.failed:
        return Text(LocaleKeys.add_volumes_failed.tr(), style: style);
    }
  }

  /// The volumes as they will be added, so a wrong match shows before.
  /// Plain rows, not a list view: the dialog measures its content's width
  Widget _buildVolumes(List<Book> books, ThemeData theme) {
    final style = theme.textTheme.bodySmall;
    final muted = style?.copyWith(color: theme.colorScheme.outline);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 160),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (final book in books)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 40,
                      child: Text(_number(book), style: style),
                    ),
                    Expanded(
                      child: Text(
                        _details(book) ?? LocaleKeys.add_volumes_no_isbn.tr(),
                        style: _details(book) == null ? muted : style,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _number(Book book) {
    final volume = book.seriesInfo.volume;
    return volume == null
        ? book.title
        : LocaleKeys.volume_number.tr(args: [formatVolume(volume)]);
  }

  // the publisher and date of the record found, or its ISBN; null without
  String? _details(Book book) {
    final isbn = book.isbn;
    if (isbn == null) return null;
    final details = [
      if (book.publisher != null) book.publisher!,
      if (book.publicationDate != null) book.publicationDate!,
    ].join(' · ');
    return details.isEmpty ? isbn : details;
  }

  Widget _buildNumber(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        // volumes of 4 digits aren't found in titles
        LengthLimitingTextInputFormatter(3),
      ],
      decoration: InputDecoration(labelText: label.tr()),
      onChanged: (_) => setState(() {}),
    );
  }

  String _statusLabel(BookStatus status) {
    switch (status) {
      case BookStatus.read:
        return LocaleKeys.books_finished.tr();
      case BookStatus.inProgress:
        return LocaleKeys.books_in_progress.tr();
      case BookStatus.forLater:
        return LocaleKeys.books_for_later.tr();
      case BookStatus.unfinished:
        return LocaleKeys.books_unfinished.tr();
    }
  }
}
