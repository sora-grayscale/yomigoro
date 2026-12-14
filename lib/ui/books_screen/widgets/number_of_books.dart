import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';

class NumberOfBooks extends StatelessWidget {
  const NumberOfBooks({
    super.key,
    required this.filteredBooksCount,
    required this.allBooksCount,
  });

  final int filteredBooksCount;
  final int allBooksCount;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: BlocBuilder<DisplayCubit, DisplayState>(builder: (context, state) {
        // books hidden by filters are always told
        final filtered = filteredBooksCount != allBooksCount;
        if (state.showNumberOfBooks == false && !filtered) {
          return const SizedBox(height: 20);
        }

        final colors = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (filtered) ...[
                Icon(Icons.filter_alt, size: 14, color: colors.primary),
                const SizedBox(width: 4),
              ],
              Text(
                filtered
                    ? LocaleKeys.books_count_filtered.tr(
                        args: ['$filteredBooksCount', '$allBooksCount'],
                      )
                    : LocaleKeys.books_count.tr(args: ['$allBooksCount']),
                style: TextStyle(
                  fontSize: 13,
                  color: filtered ? colors.primary : null,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
