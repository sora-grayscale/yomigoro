import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';

/// The category of a book, which is changed with a tap
class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.book});

  final Book book;

  Future<void> _choose(BuildContext context) async {
    final current = context.read<CurrentBookCubit>();
    final key = book.seriesInfo.seriesKey;
    final series = [
      for (final other in bookCubit.allBooksNow ?? const <Book>[])
        if (other.id != book.id &&
            key != null &&
            other.seriesInfo.seriesKey == key)
          other,
    ];
    final chosen = await showModalBottomSheet<_Choice>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _CategorySheet(book: book, volumes: series.length + 1),
    );
    if (chosen == null) return;
    final changed = await bookCubit.setCategory(
        [book, if (chosen.wholeSeries) ...series], chosen.category);
    if (current.state.id == book.id) current.setBook(changed.first);
  }

  @override
  Widget build(BuildContext context) {
    final category = categoryOf(book);
    final colors = Theme.of(context).colorScheme;
    return ActionChip(
      visualDensity: VisualDensity.compact,
      avatar: category == null
          ? Icon(Icons.add_rounded, size: 18, color: colors.onSurfaceVariant)
          : null,
      label: Text(category?.label.tr() ?? LocaleKeys.category_choose.tr()),
      onPressed: () => _choose(context),
    );
  }
}

class _Choice {
  const _Choice(this.category, {required this.wholeSeries});

  final BookCategory? category;
  final bool wholeSeries;
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.book, required this.volumes});

  final Book book;

  /// Books of its series, with it
  final int volumes;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late bool _wholeSeries = widget.volumes > 1;

  void _choose(BookCategory? category) =>
      Navigator.pop(context, _Choice(category, wholeSeries: _wholeSeries));

  @override
  Widget build(BuildContext context) {
    final now = categoryOf(widget.book);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(LocaleKeys.category.tr(),
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final category in BookCategory.values)
            ChoiceChip(
              label: Text(category.label.tr()),
              selected: category == now,
              showCheckmark: false,
              onSelected: (_) => _choose(category),
            ),
        ]),
        if (widget.volumes > 1)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(LocaleKeys.category_whole_series
                .tr(args: ['${widget.volumes}'])),
            value: _wholeSeries,
            onChanged: (value) => setState(() => _wholeSeries = value),
          ),
        if (widget.book.category != null)
          TextButton(
            onPressed: () => _choose(null),
            child: Text(LocaleKeys.category_auto.tr()),
          ),
      ]),
    );
  }
}
