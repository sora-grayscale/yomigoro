import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';

IconData _icon(ShelfTab target) {
  switch (target) {
    case ShelfTab.read:
      return Icons.task_alt_rounded;
    case ShelfTab.inProgress:
      return Icons.auto_stories_outlined;
    case ShelfTab.forLater:
      return Icons.bookmark_add_outlined;
    case ShelfTab.wanted:
      return Icons.favorite_border_rounded;
    case ShelfTab.unfinished:
      return Icons.not_interested_rounded;
  }
}

String _label(ShelfTab target) {
  switch (target) {
    case ShelfTab.read:
      return LocaleKeys.add_as_read.tr();
    case ShelfTab.inProgress:
      return LocaleKeys.add_in_progress.tr();
    case ShelfTab.forLater:
      return LocaleKeys.add_to_pile.tr();
    case ShelfTab.wanted:
      return LocaleKeys.add_to_wanted.tr();
    case ShelfTab.unfinished:
      return LocaleKeys.add_unfinished.tr();
  }
}

/// Said once a book is there
String quickAddedLabel(ShelfTab target) {
  switch (target) {
    case ShelfTab.read:
      return LocaleKeys.added_as_read.tr();
    case ShelfTab.inProgress:
      return LocaleKeys.added_in_progress.tr();
    case ShelfTab.forLater:
      return LocaleKeys.added_to_pile.tr();
    case ShelfTab.wanted:
      return LocaleKeys.added_to_wanted.tr();
    case ShelfTab.unfinished:
      return LocaleKeys.added_unfinished.tr();
  }
}

/// Adds a book to [target] with one press, or to any other place of the
/// shelf from the arrow beside it
class QuickAddButton extends StatelessWidget {
  const QuickAddButton({
    super.key,
    required this.target,
    required this.onAdd,
    this.saving = false,
  });

  final ShelfTab target;

  /// null when nothing can be added now
  final ValueChanged<ShelfTab>? onAdd;
  final bool saving;

  static const _corner = Radius.circular(24);
  static const _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final onAdd = saving ? null : this.onAdd;
    // of one height, also when the words are on two lines
    return IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadiusDirectional.horizontal(
                      start: _corner, end: _inner),
                ),
              ),
              onPressed: onAdd == null ? null : () => onAdd(target),
              icon: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(_icon(target), size: 19),
              label: Text(_label(target)),
            ),
          ),
          const SizedBox(width: 2),
          MenuAnchor(
            // a press beside the menu closes it, and adds nothing
            consumeOutsideTap: true,
            menuChildren: [
              for (final other in ShelfTab.values)
                // nobody gives up a book as they find it
                if (other != target && other != ShelfTab.unfinished)
                  MenuItemButton(
                    leadingIcon: Icon(_icon(other), size: 20),
                    onPressed: onAdd == null ? null : () => onAdd(other),
                    child: Text(_label(other)),
                  ),
            ],
            builder: (context, menu, _) => Tooltip(
              message: LocaleKeys.add_elsewhere.tr(),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadiusDirectional.horizontal(
                        start: _inner, end: _corner),
                  ),
                ),
                onPressed: onAdd == null
                    ? null
                    : () => menu.isOpen ? menu.close() : menu.open(),
                child: const Icon(Icons.arrow_drop_down_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
