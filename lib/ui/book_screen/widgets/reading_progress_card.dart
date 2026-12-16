import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/page_dialog.dart';

/// The page being read now, for a book that is being read. A book whose
/// pages aren't known has the page only, and a way to add them.
class ReadingProgressCard extends StatefulWidget {
  const ReadingProgressCard({
    super.key,
    required this.book,
    required this.onChanged,
    required this.onPagesChanged,
  });

  final Book book;

  // when the slider is let go, or a page is typed
  final void Function(int page) onChanged;

  // the number of pages of the book, typed here
  final void Function(int pages) onPagesChanged;

  @override
  State<ReadingProgressCard> createState() => _ReadingProgressCardState();
}

class _ReadingProgressCardState extends State<ReadingProgressCard> {
  late double _page = _savedPage;

  int? get _pages {
    final pages = widget.book.pages;
    return pages != null && pages > 0 ? pages : null;
  }

  double get _savedPage {
    final page = widget.book.currentPage ?? 0;
    final pages = _pages;
    return (pages != null ? page.clamp(0, pages) : page).toDouble();
  }

  @override
  void didUpdateWidget(covariant ReadingProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.currentPage != widget.book.currentPage ||
        oldWidget.book.pages != widget.book.pages) {
      _page = _savedPage;
    }
  }

  Future<void> _enterPage() async {
    final page = await askPage(
      context,
      title: LocaleKeys.page_now.tr(),
      current: _page.round(),
      total: _pages,
    );
    if (page == null || !mounted) return;
    setState(() => _page = page.toDouble());
    widget.onChanged(page);
  }

  Future<void> _enterPages() async {
    final pages = await askPage(
      context,
      title: LocaleKeys.add_total_pages.tr(),
      current: 0,
      min: _page.round() > 0 ? _page.round() : 1,
    );
    if (pages == null || pages <= 0 || !mounted) return;
    widget.onPagesChanged(pages);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page.round();
    final pages = _pages;
    final percent = pages != null ? (_page / pages * 100).round() : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 10, 15, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                LocaleKeys.reading_progress.tr(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              // a page is typed faster than it's found with the slider
              TextButton.icon(
                onPressed: _enterPage,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(
                  pages != null
                      ? '${LocaleKeys.page_of.tr(args: ['$page', '$pages'])}'
                          ' ($percent%)'
                      : LocaleKeys.page_at.tr(args: ['$page']),
                ),
              ),
            ],
          ),
          if (pages != null)
            Slider(
              value: _page,
              max: pages.toDouble(),
              divisions: pages <= 2000 ? pages : null,
              label: '$page',
              onChanged: (value) => setState(() => _page = value),
              onChangeEnd: (value) => widget.onChanged(value.round()),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _enterPages,
                child: Text(LocaleKeys.add_total_pages.tr()),
              ),
            ),
        ],
      ),
    );
  }
}
