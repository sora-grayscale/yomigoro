import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/ui/add_book_screen/widgets/book_text_field.dart';
import 'package:openreads/ui/books_screen/widgets/tag_filter_chip.dart';
import 'package:openreads/ui/common/keyboard_dismissable.dart';

class SetDefaultBookTagsScreen extends StatelessWidget {
  SetDefaultBookTagsScreen({super.key});
  final _searchController = TextEditingController();

  void onTagChipPressed(BuildContext context, String tag) {
    FocusScope.of(context).unfocus();
    context.read<DefaultBookTagsCubit>().updateTag(tag);
  }

  void _submitNewTag(BuildContext context, String input) {
    final newTag = input.trim();

    if (newTag.isEmpty) {
      _searchController.clear();
      return;
    }

    context.read<DefaultBookTagsCubit>().updateTag(newTag);

    _searchController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismissible(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            LocaleKeys.set_default_tags.tr(),
            style: const TextStyle(fontSize: 18),
          ),
        ),
        // the field first: the tags can be more than the screen
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              10, 10, 10, 10 + MediaQuery.paddingOf(context).bottom),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                LocaleKeys.add_new_default_tag.tr(),
                style: const TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(height: 10),
            BookTextField(
              controller: _searchController,
              keyboardType: TextInputType.name,
              maxLength: 99,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.none,
              onSubmitted: (input) => _submitNewTag(context, input),
            ),
            const SizedBox(height: 20),
            StreamBuilder<List<String>>(
              stream: bookCubit.tags,
              builder: (context, allTags) =>
                  BlocBuilder<DefaultBookTagsCubit, List<String>>(
                builder: (_, defaultTags) => Wrap(
                  children: _buildTagChips(
                    context,
                    allTags.data ?? [],
                    defaultTags,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTagChips(
    BuildContext context,
    List<String> allTags,
    List<String> defaultTags,
  ) {
    final chips = List<Widget>.empty(growable: true);

    for (var tag in defaultTags) {
      TagFilterChip chip = TagFilterChip(
        tag: tag,
        selected: true,
        onTagChipPressed: (_) => onTagChipPressed(context, tag),
        invertColors: true,
      );

      chips.add(chip);
    }

    for (var tag in allTags) {
      if (defaultTags.contains(tag)) continue;

      TagFilterChip chip = TagFilterChip(
        tag: tag,
        selected: defaultTags.contains(tag),
        onTagChipPressed: (_) => onTagChipPressed(context, tag),
        invertColors: true,
      );

      chips.add(chip);
    }

    return chips;
  }
}
