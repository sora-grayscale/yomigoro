import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_event.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/ui/books_screen/widgets/classify_sheet.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/common/choice_pill.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/home_screen/widgets/sort_bottom_sheet.dart';

/// What a list of the shelf is looked through by, above its books: the
/// order and filters, the authors, and how many books there are
class BrowseRow extends StatelessWidget {
  const BrowseRow({
    super.key,
    required this.status,
    required this.shown,
    required this.all,
    this.categories = const [],
  });

  /// Of the books of the list
  final BookStatus status;

  /// The books the filters leave, of [all]
  final int shown;
  final int all;

  /// Those the books are of
  final List<BookCategory> categories;

  @override
  Widget build(BuildContext context) {
    final bloc = sortBlocOf(context, status, listen: true);
    final state = bloc.state;
    final filtered = shown != all;
    final byAuthor = state.grouping == BookGrouping.author;
    final text = DiaryText(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
      child: Row(children: [
        Expanded(
          child: ShaderMask(
            shaderCallback: (box) => LinearGradient(
              colors: const [Colors.black, Colors.transparent],
              stops: [1 - (20 / box.width).clamp(0.0, 1.0), 1],
            ).createShader(box),
            blendMode: BlendMode.dstIn,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(right: 20),
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                IconButton(
                  onPressed: () => showSortSheet(context),
                  // the dot is only seen
                  tooltip: state.hasFilters
                      ? '${LocaleKeys.sort_filter.tr()}\n'
                          '${LocaleKeys.filters_on.tr()}'
                      : LocaleKeys.sort_filter.tr(),
                  icon: Badge(
                    isLabelVisible: state.hasFilters,
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: const Icon(Icons.tune_rounded, size: 22),
                  ),
                ),
                const SizedBox(width: 4),
                ChoicePill(
                  label: LocaleKeys.by_author.tr(),
                  selected: byAuthor,
                  onSelected: (on) => bloc.add(ChangeGroupingEvent(
                      on ? BookGrouping.author : BookGrouping.series)),
                ),
                if (categories.isNotEmpty)
                  Container(
                    width: 1,
                    height: 20,
                    margin: const EdgeInsets.only(left: 12, right: 4),
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                for (final category in categories) ...[
                  const SizedBox(width: 8),
                  ChoicePill(
                    label: category.label.tr(),
                    selected: state.category == category.name,
                    onSelected: (on) => bloc
                        .add(ChangeCategoryEvent(on ? category.name : null)),
                  ),
                ],
                const ClassifyChip(),
              ]),
            ),
          ),
        ),
        BlocBuilder<DisplayCubit, DisplayState>(builder: (context, display) {
          // books hidden by filters are always told
          if (!display.showNumberOfBooks && !filtered) return const SizedBox();
          return Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              filtered
                  ? LocaleKeys.books_count_of.tr(args: ['$shown', '$all'])
                  : LocaleKeys.books_count.tr(args: ['$all']),
              style: filtered
                  ? text.meta?.copyWith(color: text.colors.primary)
                  : text.meta,
            ),
          );
        }),
      ]),
    );
  }
}
