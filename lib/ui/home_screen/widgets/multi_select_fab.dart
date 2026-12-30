import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_merge.dart';
import 'package:openreads/core/helpers/status_change.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/home_screen/widgets/metadata_sheet.dart';
import 'package:openreads/ui/series_screen/series_name_dialog.dart';

class MultiSelectFAB extends StatelessWidget {
  const MultiSelectFAB({super.key});

  Future<void> _editMetadata(
      BuildContext context, List<int> selection, BulkEditOption field) async {
    final ids = selection.toSet();
    Widget sheet(BuildContext context) =>
        MetadataSheet(field: field, count: ids.length);
    final value = Platform.isIOS
        ? await showCupertinoModalBottomSheet<String>(
            context: context, expand: false, builder: sheet)
        : await showModalBottomSheet<String>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: sheet);
    if (value == null) return;
    final Future<void> Function() undo;
    try {
      undo = await bookCubit.undoable(
          ids, () => bookCubit.updateMetadata(ids, field, value));
    } catch (_) {
      snackbarKey.currentState?.showSnackBar(SnackBar(
          content: Text(LocaleKeys.bulk_update_unsuccessful_message.tr())));
      return;
    }
    _showUpdated(undo);
  }

  static void _showUpdated(Future<void> Function() undo) =>
      snackbarKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          // the action is offered for a while, not until it's swiped away
          persist: false,
          duration: const Duration(seconds: 6),
          content: Text(LocaleKeys.update_successful_message.tr()),
          action: SnackBarAction(
            label: LocaleKeys.undo.tr(),
            onPressed: () async {
              try {
                await undo();
              } catch (e) {
                snackbarKey.currentState?.showSnackBar(
                  SnackBar(content: Text(e.toString())),
                );
              }
            },
          ),
        ));

  static String _targetName(StatusTarget target) {
    switch (target) {
      case StatusTarget.reading:
        return LocaleKeys.book_status_in_progress.tr();
      case StatusTarget.finished:
      case StatusTarget.finishedUndated:
        return LocaleKeys.book_status_finished.tr();
      case StatusTarget.toRead:
        return LocaleKeys.book_status_for_later.tr();
      case StatusTarget.wanted:
        return LocaleKeys.book_status_wanted.tr();
      case StatusTarget.left:
        return LocaleKeys.book_status_unfinished.tr();
    }
  }

  // in the list: the two ways of finishing told apart
  static String _targetLabel(StatusTarget target) {
    switch (target) {
      case StatusTarget.finished:
        return LocaleKeys.finished_today.tr();
      case StatusTarget.finishedUndated:
        return LocaleKeys.finished_undated.tr();
      default:
        return _targetName(target);
    }
  }

  static IconData _targetIcon(StatusTarget target) {
    switch (target) {
      case StatusTarget.reading:
        return Icons.autorenew;
      case StatusTarget.finished:
        return Icons.done;
      case StatusTarget.finishedUndated:
        return Icons.done_all;
      case StatusTarget.toRead:
        return Icons.timelapse;
      case StatusTarget.wanted:
        return Icons.shopping_bag_outlined;
      case StatusTarget.left:
        return Icons.not_interested;
    }
  }

  // e.g. books read before the app, marked 読了 at once
  Future<void> _changeStatus(
      BuildContext context, List<int> selectedIds) async {
    final target = await showModalBottomSheet<StatusTarget>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  LocaleKeys.change_status.tr(),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final target in StatusTarget.values)
                ListTile(
                  leading: Icon(_targetIcon(target)),
                  title: Text(_targetLabel(target)),
                  onTap: () => Navigator.of(context).pop(target),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Text(
                  LocaleKeys.bulk_status_note.tr(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (target == null || !context.mounted) return;
    // the selection is ended even if the page changed while saving
    final selection = context.read<SelectedBooksCubit>();

    // each book as it's saved now, e.g. with a rating given since the list
    // was loaded; one deleted meanwhile is left alone
    final ids = selectedIds.toSet();
    final now = DateTime.now();
    final before = <Book>[];
    final changed = <Book>[];
    for (final id in ids) {
      final book = await bookCubit.repository.getBook(id);
      if (book == null || book.deleted) continue;
      final result = withStatus(book, target, now);
      if (result == null) continue;
      before.add(book);
      changed.add(result);
    }

    if (changed.isEmpty) {
      snackbarKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(LocaleKeys.bulk_status_none.tr())),
        );
      return;
    }

    try {
      await bookCubit.updateStatuses(changed);
    } catch (e) {
      snackbarKey.currentState?.showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
      return;
    }
    selection.resetSelection();

    final unchanged = ids.length - changed.length;
    snackbarKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        // the action is offered for a while, not until it's swiped away
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text([
          LocaleKeys.bulk_status_changed.plural(
            changed.length,
            args: ['${changed.length}', _targetName(target)],
          ),
          if (unchanged > 0) LocaleKeys.bulk_status_unchanged.plural(unchanged),
        ].join('\n')),
        action: SnackBarAction(
          label: LocaleKeys.undo.tr(),
          onPressed: () async {
            // only what the change changed, on the books as they are now
            try {
              final undone = <Book>[];
              for (var i = 0; i < before.length; i++) {
                final current =
                    await bookCubit.repository.getBook(before[i].id!);
                if (current == null) continue;
                undone.add(undoneChange(current, before[i], changed[i]));
              }
              await bookCubit.updateStatuses(undone);
            } catch (e) {
              snackbarKey.currentState?.showSnackBar(
                SnackBar(content: Text(e.toString())),
              );
            }
          },
        ),
      ));
  }

  // e.g. volumes whose titles were written differently
  Future<void> _groupIntoSeries(
    BuildContext context,
    List<int> selectedIds,
  ) async {
    final library = await bookCubit.allBooks.first;
    final ids = selectedIds.toSet();
    final books = library.where((e) => ids.contains(e.id)).toList();
    if (books.isEmpty || !context.mounted) return;

    final name = await showDialog<String>(
      context: context,
      builder: (context) => SeriesNameDialog(
        count: books.length,
        title: LocaleKeys.group_into_series.tr(),
        initialName: suggestedSeriesName(books),
        suggestions: seriesNames(library),
      ),
    );
    if (name == null || !context.mounted) return;

    // the author is part of the series
    String? author = authorToAlign(name, books, library);
    if (author != null) {
      final align = await confirmAlignAuthors(context, author);
      if (align == null || !context.mounted) return;
      if (!align) author = null;
    }

    final grouped = groupedIntoSeries(
      name,
      books,
      author: author,
      now: DateTime.now(),
    );
    final Future<void> Function() undo;
    try {
      undo = await bookCubit.undoable(
        {for (final book in books) book.id!},
        () => bookCubit.updateSeries(grouped, alignAuthors: author != null),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocaleKeys.internal_error.tr())),
        );
      }
      return;
    }
    if (!context.mounted) return;

    context.read<SelectedBooksCubit>().resetSelection();
    _showUpdated(undo);
  }

  // deleted books can be restored, so it isn't asked: undone at once
  Future<void> _deleteBooks(
    BuildContext context,
    List<int> selectedList,
  ) async {
    final ids = selectedList.toSet();
    if (ids.isEmpty) return;
    final selection = context.read<SelectedBooksCubit>();

    // all at once, and the lists are refreshed before they can be tapped
    try {
      await bookCubit.setDeleted(ids, true);
    } catch (e) {
      snackbarKey.currentState?.showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
      return;
    }
    selection.resetSelection();

    snackbarKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        // the action is offered for a while, not until it's swiped away
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(LocaleKeys.book_deleted.tr()),
        action: SnackBarAction(
          label: LocaleKeys.undo.tr(),
          onPressed: () => bookCubit.setDeleted(ids, false),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SelectedBooksCubit, List<int>>(
      builder: (context, selectedList) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 00),
          child: SpeedDial(
            spacing: 20,
            dialRoot: (ctx, open, toggleChildren) {
              return FloatingActionButton(
                onPressed: toggleChildren,
                child: const FaIcon(FontAwesomeIcons.penToSquare),
              );
            },
            childPadding: const EdgeInsets.all(5),
            spaceBetweenChildren: 10,
            children: [
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.bookmark,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.change_status.tr(),
                onTap: () => _changeStatus(context, selectedList),
              ),
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.bookOpen,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.change_book_format.tr(),
                onTap: () =>
                    _editMetadata(context, selectedList, BulkEditOption.format),
              ),
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.book,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.change_books_publisher.tr(),
                onTap: () => _editMetadata(
                    context, selectedList, BulkEditOption.publisher),
              ),
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.user,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.change_books_author.tr(),
                onTap: () =>
                    _editMetadata(context, selectedList, BulkEditOption.author),
              ),
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.layerGroup,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.group_into_series.tr(),
                onTap: () => _groupIntoSeries(context, selectedList),
              ),
              SpeedDialChild(
                child: FaIcon(
                  FontAwesomeIcons.trash,
                  color: Theme.of(context).colorScheme.onTertiary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.tertiary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.delete_books.tr(),
                onTap: () => _deleteBooks(context, selectedList),
              ),
            ],
          ),
        );
      },
    );
  }
}
