import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/core/helpers/search_text.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// Asks a page number from [min] to [total], or to any page when the
/// total isn't known. Null when cancelled.
Future<int?> askPage(
  BuildContext context, {
  required String title,
  required int current,
  int min = 0,
  int? total,
}) {
  return showDialog<int>(
    context: context,
    builder: (context) => _PageDialog(
      title: title,
      current: current,
      min: min,
      total: total,
    ),
  );
}

class _PageDialog extends StatefulWidget {
  const _PageDialog({
    required this.title,
    required this.current,
    required this.min,
    required this.total,
  });

  final String title;
  final int current;
  final int min;
  final int? total;

  @override
  State<_PageDialog> createState() => _PageDialogState();
}

class _PageDialogState extends State<_PageDialog> {
  late final _controller = TextEditingController(text: _text)
    ..selection = TextSelection(baseOffset: 0, extentOffset: _text.length);

  late final String _text = widget.current > 0 ? '${widget.current}' : '';

  int? get _page {
    final page = int.tryParse(_controller.text.trim());
    if (page == null || page < widget.min) return null;
    final total = widget.total;
    return total == null || page <= total ? page : null;
  }

  void _setPage(int value) {
    final text = '$value';
    setState(() => _controller.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length)));
  }

  Widget _shortcuts() {
    final value = _page;
    final base = _controller.text.isEmpty ? 0 : value;
    final max = (widget.total ?? 99999).clamp(0, 99999);
    final delta = (value ?? widget.current) - widget.current;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      Wrap(spacing: 4, children: [
        for (final step in [1, 10, 30])
          FilledButton.tonal(
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(44, 40)),
            onPressed: base == null || base + step > max
                ? null
                : () => _setPage(base + step),
            child: Text('+$step'),
          ),
        IconButton(
          tooltip: LocaleKeys.page_reset.tr(),
          onPressed:
              value == widget.current ? null : () => _setPage(widget.current),
          icon: const Icon(Icons.undo_rounded),
        ),
      ]),
      if (value != null)
        Text(
            [
              if (delta != 0)
                LocaleKeys.page_delta
                    .tr(args: ['${delta > 0 ? '+' : ''}$delta']),
              if (widget.total != null)
                LocaleKeys.page_remaining
                    .tr(args: ['${widget.total! - value}']),
            ].join('  ·  '),
            style: Theme.of(context).textTheme.bodyMedium),
    ]);
  }

  void _save() {
    final page = _page;
    if (page != null) Navigator.of(context).pop(page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                // Convert full-width digits before digitsOnly discards them.
                TextInputFormatter.withFunction((old, value) => value.copyWith(
                      text: value.text.replaceAllMapped(
                          RegExp('[０-９]+'), (match) => foldWidth(match[0]!)),
                    )),
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: InputDecoration(
                suffixText: total != null
                    ? LocaleKeys.of_pages.tr(args: ['$total'])
                    : LocaleKeys.page_unit.tr(),
                // e.g. a book can't have fewer pages than the page it's at
                helperText: widget.min > 0
                    ? LocaleKeys.at_least_pages.tr(args: ['${widget.min}'])
                    : null,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            if (widget.min == 0) _shortcuts(),
          ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        TextButton(
          onPressed: _page == null ? null : _save,
          child: Text(LocaleKeys.save.tr()),
        ),
      ],
    );
  }
}
