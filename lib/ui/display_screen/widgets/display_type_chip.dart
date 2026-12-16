import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';

class DisplayTypeChip extends StatelessWidget {
  const DisplayTypeChip({
    super.key,
    required this.currentDisplayType,
    required this.displayText,
    required this.displayType,
  });

  final DisplayType currentDisplayType;
  final String displayText;
  final DisplayType displayType;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(
          const {
            DisplayType.list: Icons.view_agenda_rounded,
            DisplayType.compactList: Icons.view_list_rounded,
            DisplayType.grid: Icons.grid_view_rounded,
            DisplayType.detailedGrid: Icons.dashboard_rounded,
          }[displayType],
          size: 18),
      selectedColor: Theme.of(context).colorScheme.secondaryContainer,
      selected: currentDisplayType == displayType,
      label: Text(
        displayText,
        style: TextStyle(
          color: currentDisplayType == displayType
              ? Theme.of(context).colorScheme.onSecondaryContainer
              : null,
        ),
      ),
      showCheckmark: false,
      onSelected: (_) {
        context.read<DisplayCubit>().setDisplayType(
              displayType,
            );
      },
    );
  }
}
