import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';

class NumberOfBooks extends StatelessWidget {
  const NumberOfBooks({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: BlocBuilder<DisplayCubit, DisplayState>(
        builder: (context, state) => state.showNumberOfBooks
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text(
                  LocaleKeys.books_count.tr(args: ['$count']),
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 13),
                ),
              )
            : const SizedBox(height: 20),
      ),
    );
  }
}
