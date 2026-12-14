import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/series_merge.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/add_book_screen/widgets/book_text_field.dart';
import 'package:openreads/ui/add_book_screen/widgets/book_type_dropdown.dart';
import 'package:openreads/ui/series_screen/series_name_dialog.dart';

class MultiSelectFAB extends StatelessWidget {
  MultiSelectFAB({super.key});

  final bookTypes = [
    LocaleKeys.book_format_paperback.tr(),
    LocaleKeys.book_format_hardcover.tr(),
    LocaleKeys.book_format_ebook.tr(),
    LocaleKeys.book_format_audiobook.tr(),
  ];

  final _authorCtrl = TextEditingController();

  final _publisherCtrl = TextEditingController();

  String _getLabel(BulkEditOption bulkEditOption) {
    String label = '';
    switch (bulkEditOption) {
      case BulkEditOption.format:
        label = LocaleKeys.change_book_format.tr();
        break;
      case BulkEditOption.publisher:
        label = LocaleKeys.change_books_publisher.tr();
        break;
      case BulkEditOption.author:
        label = LocaleKeys.change_books_author.tr();
        break;
      default:
        label = '';
    }

    return label;
  }

  Widget _buildBulkEdit(BulkEditOption bulkEditOption, List<int> selectedList,
      BuildContext context) {
    Widget bulkEditWidget;
    switch (bulkEditOption) {
      case BulkEditOption.format:
        bulkEditWidget = _buildEditFormat(selectedList, context);
        break;
      case BulkEditOption.publisher:
        bulkEditWidget = _buildEditPublisher(selectedList, context);
        break;
      case BulkEditOption.author:
        bulkEditWidget = _buildEditAuthor(selectedList, context);
        break;
      default:
        bulkEditWidget = const SizedBox();
    }

    return bulkEditWidget;
  }

  Material _buildBottomSheet(
    BuildContext context,
    BulkEditOption bulkEditOption,
    List<int> selectedList,
  ) {
    return Material(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (Platform.isAndroid)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                  child: Container(
                    height: 5,
                    width: 40,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withOpacity(0.4),
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              _buildHeader(bulkEditOption),
              const SizedBox(height: 30),
              _buildBulkEdit(bulkEditOption, selectedList, context),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateBooksFormat(
    BuildContext context,
    String bookType,
    List<int> selectedIds,
  ) async {
    List<Book> booksToSync = List.empty(growable: true);
    late BookFormat selectedBookType;

    if (bookType == bookTypes[0]) {
      selectedBookType = BookFormat.paperback;
    } else if (bookType == bookTypes[1]) {
      selectedBookType = BookFormat.hardcover;
    } else if (bookType == bookTypes[2]) {
      selectedBookType = BookFormat.ebook;
    } else if (bookType == bookTypes[3]) {
      selectedBookType = BookFormat.audiobook;
    } else {
      selectedBookType = BookFormat.paperback;
    }

    for (final bookId in selectedIds) {
      Book? book = await bookCubit.getBook(bookId);

      if (book == null) continue;
      book = book.copyWith(bookFormat: selectedBookType);
      booksToSync.add(book);

      await bookCubit.updateBook(book);
    }

    if (!context.mounted) return;

    // context.read<PbSyncBloc>().add(TriggerSyncEvent(booksToSync: booksToSync));
  }

  Future<void> _updateBooksPublisher(
    BuildContext context,
    List<int> selectedIds,
  ) async {
    List<Book> booksToSync = List.empty(growable: true);
    final publisher = _publisherCtrl.text;

    if (publisher.isEmpty) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            LocaleKeys.bulk_update_unsuccessful_message.tr(),
          ),
        ),
      );
      return;
    }

    for (final bookId in selectedIds) {
      Book? book = await bookCubit.getBook(bookId);

      if (book == null) continue;
      book = book.copyWith(publisher: publisher);
      booksToSync.add(book);

      await bookCubit.updateBook(book);
    }

    if (!context.mounted) return;

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(LocaleKeys.update_successful_message.tr())),
    );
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
    for (final book in grouped) {
      await bookCubit.updateBook(book);
    }
    if (!context.mounted) return;

    context.read<SelectedBooksCubit>().resetSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(LocaleKeys.update_successful_message.tr())),
    );
  }

  Future<void> _updateBooksAuthor(
    BuildContext context,
    List<int> selectedIds,
  ) async {
    List<Book> booksToSync = List.empty(growable: true);
    final author = _authorCtrl.text;

    if (author.isEmpty) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            LocaleKeys.bulk_update_unsuccessful_message.tr(),
          ),
        ),
      );
    }

    for (final bookId in selectedIds) {
      Book? book = await bookCubit.getBook(bookId);

      if (book == null) continue;
      final changed = book.copyWith(author: author);
      // the reading is of the old author
      if (author != book.author) changed.authorReading = null;
      book = changed;
      booksToSync.add(book);

      await bookCubit.updateBook(book);
    }

    // if (context.mounted) {
    //   context
    //       .read<PbSyncBloc>()
    //       .add(TriggerSyncEvent(booksToSync: booksToSync));
    // }

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(LocaleKeys.update_successful_message.tr())),
    );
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
                  FontAwesomeIcons.bookOpen,
                  color: Theme.of(context).colorScheme.onSecondary,
                  size: 18,
                ),
                backgroundColor: Theme.of(context).colorScheme.secondary,
                labelBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                label: LocaleKeys.change_book_format.tr(),
                onTap: () {
                  if (Platform.isIOS) {
                    showCupertinoModalBottomSheet(
                      context: context,
                      expand: false,
                      builder: (_) {
                        return _buildBottomSheet(
                          context,
                          BulkEditOption.format,
                          selectedList,
                        );
                      },
                    );
                  } else {
                    showModalBottomSheet(
                        isScrollControlled: true,
                        context: context,
                        builder: (context) {
                          return _buildBottomSheet(
                            context,
                            BulkEditOption.format,
                            selectedList,
                          );
                        });
                  }
                },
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
                onTap: () {
                  if (Platform.isIOS) {
                    showCupertinoModalBottomSheet(
                      context: context,
                      expand: false,
                      builder: (_) {
                        return _buildBottomSheet(
                          context,
                          BulkEditOption.publisher,
                          selectedList,
                        );
                      },
                    );
                  } else if (Platform.isAndroid) {
                    showModalBottomSheet(
                        isScrollControlled: true,
                        context: context,
                        builder: (context) {
                          return _buildBottomSheet(
                            context,
                            BulkEditOption.publisher,
                            selectedList,
                          );
                        });
                  }
                },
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
                onTap: () {
                  if (Platform.isIOS) {
                    showCupertinoModalBottomSheet(
                      context: context,
                      expand: false,
                      builder: (_) {
                        return _buildBottomSheet(
                          context,
                          BulkEditOption.author,
                          selectedList,
                        );
                      },
                    );
                  } else {
                    showModalBottomSheet(
                        isScrollControlled: true,
                        context: context,
                        builder: (context) {
                          return _buildBottomSheet(
                            context,
                            BulkEditOption.author,
                            selectedList,
                          );
                        });
                  }
                },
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

  Column _buildEditAuthor(List<int> selectedList, BuildContext context) {
    return Column(
      children: [
        BookTextField(
          controller: _authorCtrl,
          hint: LocaleKeys.enter_author.tr(),
          icon: Icons.person,
          keyboardType: TextInputType.name,
          maxLines: 5,
          maxLength: 255,
          textCapitalization: TextCapitalization.words,
          padding: const EdgeInsets.all(0),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                style: ButtonStyle(
                  shape: MaterialStateProperty.all(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(cornerRadius),
                    ),
                  ),
                ),
                onPressed: () => _updateBooksAuthor(context, selectedList),
                child: Text(LocaleKeys.save.tr()),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Column _buildEditPublisher(List<int> selectedList, BuildContext context) {
    return Column(
      children: [
        BookTextField(
          controller: _publisherCtrl,
          hint: LocaleKeys.enter_publisher.tr(),
          icon: Icons.library_books,
          keyboardType: TextInputType.name,
          maxLines: 5,
          maxLength: 255,
          textCapitalization: TextCapitalization.words,
          padding: const EdgeInsets.all(0),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                style: ButtonStyle(
                  shape: MaterialStateProperty.all(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(cornerRadius),
                    ),
                  ),
                ),
                onPressed: () => _updateBooksPublisher(context, selectedList),
                child: Text(LocaleKeys.save.tr()),
              ),
            ),
          ],
        ),
      ],
    );
  }

  BookTypeDropdown _buildEditFormat(
    List<int> selectedList,
    BuildContext context,
  ) {
    return BookTypeDropdown(
      bookTypes: bookTypes,
      padding: const EdgeInsets.all(0),
      changeBookType: (bookType) {
        if (bookType == null) return;
        _updateBooksFormat(context, bookType, selectedList);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(LocaleKeys.update_successful_message.tr()),
          ),
        );
      },
    );
  }

  Row _buildHeader(BulkEditOption bulkEditOption) {
    return Row(
      children: [
        Expanded(
          child: Text(
            _getLabel(bulkEditOption),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
