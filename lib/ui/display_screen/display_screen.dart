import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/display_screen/widgets/display_preview.dart';
import 'package:openreads/ui/display_screen/widgets/widgets.dart';

class DisplayScreen extends StatelessWidget {
  const DisplayScreen({super.key, this.library = const []});

  final List<Book> library;

  void _setGridSize(BuildContext context, double value) {
    context.read<DisplayCubit>().setGridSize(value.toInt());
  }

  bool _displayIsAnyGrid(DisplayState state) {
    return state.type == DisplayType.grid ||
        state.type == DisplayType.detailedGrid;
  }

  bool _displayIsList(DisplayState state) {
    return state.type == DisplayType.list;
  }

  bool _displayIsDetailedGrid(DisplayState state) {
    return state.type == DisplayType.detailedGrid;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          LocaleKeys.display.tr(),
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: BlocBuilder<DisplayCubit, DisplayState>(builder: (context, state) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildDisplayModeButtons(context, state),
              DisplayPreview(library: library, state: state),
              _option(LocaleKeys.show_current_read.tr(), state.showCurrentRead,
                  context.read<DisplayCubit>().setShowCurrentRead),
              _buildShowNumberOfBooks(context, state),
              _buildListOptions(context, state),
              _buildGridOptions(context, state),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildListOptions(BuildContext context, DisplayState state) {
    if (_displayIsAnyGrid(state)) return const SizedBox.shrink();

    return Column(
      children: [
        _buildShowBookFormat(context, state),
        _buildShowSortAttributes(context, state),
        _buildShowTags(context, state),
      ],
    );
  }

  Widget _buildGridOptions(BuildContext context, DisplayState state) {
    if (!_displayIsAnyGrid(state)) return const SizedBox.shrink();

    return Column(
      children: [
        _buildShowTitleOverCover(context, state),
        _buildGridSize(context, state),
      ],
    );
  }

  Widget _option(String title, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile.adaptive(
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        value: value,
        onChanged: onChanged,
      );

  Widget _buildShowNumberOfBooks(BuildContext context, DisplayState state) =>
      _option(LocaleKeys.show_number_of_books.tr(), state.showNumberOfBooks,
          context.read<DisplayCubit>().setShowNumberOfBooks);

  Widget _buildShowBookFormat(BuildContext context, DisplayState state) =>
      _option(LocaleKeys.show_book_format.tr(), state.bookFormatOnList,
          context.read<DisplayCubit>().setShowBookFormatOnList);

  Widget _buildShowSortAttributes(BuildContext context, DisplayState state) =>
      _displayIsList(state)
          ? _option(
              LocaleKeys.show_sort_attributes.tr(),
              state.sortAttributesOnList,
              context.read<DisplayCubit>().setShowSortAttributesOnList)
          : const SizedBox.shrink();

  Widget _buildShowTags(BuildContext context, DisplayState state) =>
      _displayIsList(state)
          ? _option(LocaleKeys.display_tags.tr(), state.tagsOnList,
              context.read<DisplayCubit>().setShowTagsOnList)
          : const SizedBox.shrink();

  Widget _buildGridSize(BuildContext context, DisplayState state) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('${LocaleKeys.grid_size.tr()} (${state.gridSize})',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          ),
          Slider.adaptive(
            value: state.gridSize.toDouble(),
            min: 2,
            max: 4,
            divisions: 2,
            label: state.gridSize.toString(),
            onChanged: (double value) {
              _setGridSize(context, value);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildShowTitleOverCover(BuildContext context, DisplayState state) =>
      _displayIsDetailedGrid(state)
          ? _option(
              LocaleKeys.show_title_over_cover.tr(),
              state.showTitleOverCover,
              context.read<DisplayCubit>().setShowTitleOverCover)
          : const SizedBox.shrink();

  Padding _buildDisplayModeButtons(BuildContext context, DisplayState state) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              DisplayTypeChip(
                currentDisplayType: state.type,
                displayText: LocaleKeys.list.tr(),
                displayType: DisplayType.list,
              ),
              DisplayTypeChip(
                currentDisplayType: state.type,
                displayText: LocaleKeys.compact_list.tr(),
                displayType: DisplayType.compactList,
              ),
              DisplayTypeChip(
                currentDisplayType: state.type,
                displayText: LocaleKeys.grid.tr(),
                displayType: DisplayType.grid,
              ),
              DisplayTypeChip(
                currentDisplayType: state.type,
                displayText: LocaleKeys.detailed_grid.tr(),
                displayType: DisplayType.detailedGrid,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
