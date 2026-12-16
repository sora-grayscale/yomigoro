import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// Collect a single change for the books selected when the sheet opened.
class MetadataSheet extends StatelessWidget {
  const MetadataSheet({super.key, required this.field, required this.count})
      : assert(field != BulkEditOption.delete);

  final BulkEditOption field;
  final int count;

  @override
  Widget build(BuildContext context) {
    final author = field == BulkEditOption.author;
    final format = field == BulkEditOption.format;
    final title = format
        ? LocaleKeys.change_book_format
        : author
            ? LocaleKeys.change_books_author
            : LocaleKeys.change_books_publisher;
    const formats = {
      BookFormat.paperback: LocaleKeys.book_format_paperback,
      BookFormat.hardcover: LocaleKeys.book_format_hardcover,
      BookFormat.ebook: LocaleKeys.book_format_ebook,
      BookFormat.audiobook: LocaleKeys.book_format_audiobook,
    };
    void submit(String text) {
      if (text.trim().isNotEmpty && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, text.trim());
      }
    }

    return Material(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title.tr(), style: Theme.of(context).textTheme.titleLarge),
              Text('${LocaleKeys.selected.tr()} $count'),
              const SizedBox(height: 16),
              if (format)
                for (final entry in formats.entries)
                  ListTile(
                      title: Text(entry.value.tr()),
                      onTap: () => submit(entry.key.name))
              else
                _MetadataInput(author: author, submit: submit),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetadataInput extends StatefulWidget {
  const _MetadataInput({required this.author, required this.submit});
  final bool author;
  final ValueChanged<String> submit;

  @override
  State<_MetadataInput> createState() => _MetadataInputState();
}

class _MetadataInputState extends State<_MetadataInput> {
  String value = '';

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            maxLength: 255,
            decoration: InputDecoration(
              labelText: (widget.author
                      ? LocaleKeys.enter_author
                      : LocaleKeys.enter_publisher)
                  .tr(),
              prefixIcon:
                  Icon(widget.author ? Icons.person : Icons.library_books),
            ),
            onChanged: (text) => setState(() => value = text.trim()),
            onSubmitted: widget.submit,
          ),
          FilledButton(
            onPressed: value.isEmpty ? null : () => widget.submit(value),
            child: Text(LocaleKeys.save.tr()),
          ),
        ],
      );
}
