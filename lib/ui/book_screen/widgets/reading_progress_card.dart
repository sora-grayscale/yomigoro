import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';

/// The page being read now, for a book that is being read
class ReadingProgressCard extends StatefulWidget {
  const ReadingProgressCard({
    super.key,
    required this.book,
    required this.onChanged,
  });

  final Book book;

  // when the slider is let go
  final void Function(int page) onChanged;

  @override
  State<ReadingProgressCard> createState() => _ReadingProgressCardState();
}

class _ReadingProgressCardState extends State<ReadingProgressCard> {
  late double _page = _savedPage;

  int get _pages => widget.book.pages!;

  double get _savedPage =>
      (widget.book.currentPage ?? 0).clamp(0, _pages).toDouble();

  @override
  void didUpdateWidget(covariant ReadingProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.currentPage != widget.book.currentPage ||
        oldWidget.book.pages != widget.book.pages) {
      _page = _savedPage;
    }
  }

  Future<void> _enterPage() async {
    final controller = TextEditingController(text: '${_page.round()}')
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: '${_page.round()}'.length,
      );

    int? valid(String text) {
      final page = int.tryParse(text.trim());
      return page != null && page >= 0 && page <= _pages ? page : null;
    }

    final page = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final page = valid(controller.text);
          void save() {
            if (page != null) Navigator.of(context).pop(page);
          }

          return AlertDialog(
            title: Text(LocaleKeys.page_now.tr()),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                suffixText: LocaleKeys.of_pages.tr(args: ['$_pages']),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => save(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(LocaleKeys.cancel.tr()),
              ),
              TextButton(
                onPressed: page == null ? null : save,
                child: Text(LocaleKeys.save.tr()),
              ),
            ],
          );
        },
      ),
    );
    // not disposed here: the dialog still shows it while it closes

    if (page == null || !mounted) return;
    setState(() => _page = page.toDouble());
    widget.onChanged(page);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page.round();
    final percent = (_page / _pages * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 10, 15, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                LocaleKeys.reading_progress.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              // a page is typed faster than it's found with the slider
              TextButton.icon(
                onPressed: _enterPage,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(
                  '${LocaleKeys.page_of.tr(args: ['$page', '$_pages'])}'
                  ' ($percent%)',
                ),
              ),
            ],
          ),
          Slider(
            value: _page,
            max: _pages.toDouble(),
            divisions: _pages <= 2000 ? _pages : null,
            label: '$page',
            onChanged: (value) => setState(() => _page = value),
            onChangeEnd: (value) => widget.onChanged(value.round()),
          ),
        ],
      ),
    );
  }
}
