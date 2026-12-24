import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/ja/shelf_classifier.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/classify_sheet.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/home_screen/widgets/sort_bottom_sheet.dart';

/// Above the books of a tab: which of them are shown and how many, and the
/// way to all of how they are shown
class BrowseRow extends StatelessWidget {
  const BrowseRow({
    super.key,
    required this.tab,
    required this.shown,
    required this.books,
  });

  final ShelfTab tab;

  /// How many the category and the filters leave
  final int shown;

  /// All of the tab
  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    final filtered = sortBlocOf(context, tab, listen: true).state.hasFilters;
    final display = context.watch<DisplayCubit>().state;
    final category = BookCategory.of(display.category);
    final text = DiaryText(context);
    final name = category?.label.tr() ?? LocaleKeys.diary_kind_all.tr();
    // books hidden by filters are always told
    final count = filtered
        ? LocaleKeys.books_count_of
            .tr(args: ['$shown', '${_in(category).length}'])
        : display.showNumberOfBooks
            ? LocaleKeys.books_count.tr(args: ['$shown'])
            : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PopupMenuButton<VoidCallback>(
              tooltip: LocaleKeys.browse_category.tr(),
              position: PopupMenuPosition.under,
              onSelected: (action) => action(),
              itemBuilder: (_) => _menu(context, category),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: name, style: text.title),
                        if (count != null)
                          TextSpan(text: '  $count', style: text.meta),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded,
                      size: 20, color: text.colors.onSurfaceVariant),
                ]),
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () => showSortSheet(context),
          // the dot is only seen
          tooltip: filtered
              ? '${LocaleKeys.display.tr()}\n${LocaleKeys.filters_on.tr()}'
              : LocaleKeys.display.tr(),
          icon: Badge(
            isLabelVisible: filtered,
            backgroundColor: text.colors.primary,
            child: const Icon(Icons.tune_rounded, size: 22),
          ),
        ),
      ]),
    );
  }

  Iterable<Book> _in(BookCategory? category) => category == null
      ? books
      : books.where((book) => categoryOf(book) == category);

  List<PopupMenuEntry<VoidCallback>> _menu(
      BuildContext context, BookCategory? chosen) {
    final display = context.read<DisplayCubit>();
    PopupMenuEntry<VoidCallback> item(BookCategory? category) =>
        CheckedPopupMenuItem(
          checked: category == chosen,
          value: () => display.setCategory(category?.name),
          child: Row(children: [
            Expanded(
              child:
                  Text(category?.label.tr() ?? LocaleKeys.diary_kind_all.tr()),
            ),
            const SizedBox(width: 16),
            Text('${_in(category).length}', style: DiaryText(context).meta),
          ]),
        );

    final progress = ShelfClassifier.shelf.progress.value;
    final running = progress?.running ?? false;
    return [
      item(null),
      for (final category in categoriesIn(books, and: chosen)) item(category),
      // while there are some it isn't known of
      if (running ||
          ShelfClassifier.pending(bookCubit.allBooksNow ?? const [])
              .isNotEmpty) ...[
        const PopupMenuDivider(),
        PopupMenuItem(
          value: () {
            if (context.mounted) showClassifySheet(context);
          },
          child: Text(running
              ? LocaleKeys.classify_running
                  .tr(args: ['${progress!.done}', '${progress.total}'])
              : LocaleKeys.classify.tr()),
        ),
      ],
    ];
  }
}
