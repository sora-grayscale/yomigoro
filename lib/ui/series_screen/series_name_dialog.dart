import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// Asks for a series name, with the series of the library as suggestions
/// Asks whether to change the author of books to [author], so they can be
/// in one series. Null if canceled.
Future<bool?> confirmAlignAuthors(BuildContext context, String author) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(LocaleKeys.align_authors_title.tr()),
      content: Text(LocaleKeys.align_authors.tr(args: [author])),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(LocaleKeys.keep_authors.tr()),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(LocaleKeys.align.tr()),
        ),
      ],
    ),
  );
}

class SeriesNameDialog extends StatefulWidget {
  const SeriesNameDialog({
    super.key,
    required this.count,
    required this.title,
    required this.initialName,
    required this.suggestions,
  });

  final int count;
  final String title;
  final String initialName;
  final List<String> suggestions;

  @override
  State<SeriesNameDialog> createState() => _SeriesNameDialogState();
}

class _SeriesNameDialogState extends State<SeriesNameDialog> {
  late String _name = widget.initialName;

  @override
  Widget build(BuildContext context) {
    final name = _name.trim();
    final count = LocaleKeys.series_books_count.tr(args: ['${widget.count}']);

    return AlertDialog(
      scrollable: true,
      title: Text('${widget.title} · $count'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Autocomplete<String>(
            initialValue: TextEditingValue(text: widget.initialName),
            optionsBuilder: (value) {
              final query = value.text.trim().toLowerCase();
              return widget.suggestions
                  .where((e) => e.toLowerCase().contains(query))
                  .take(20);
            },
            onSelected: (value) => setState(() => _name = value),
            fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
              return TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: LocaleKeys.series_name.tr(),
                ),
                onChanged: (value) => setState(() => _name = value),
                // the typed name, not the first suggestion
                onSubmitted: (_) {
                  final name = _name.trim();
                  if (name.isNotEmpty) Navigator.of(context).pop(name);
                },
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            LocaleKeys.series_name_hint.tr(),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        FilledButton(
          onPressed:
              name.isEmpty ? null : () => Navigator.of(context).pop(name),
          child: Text(LocaleKeys.save.tr()),
        ),
      ],
    );
  }
}
