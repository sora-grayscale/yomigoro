import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/add_book_screen/add_book_screen.dart';

class BookScreenAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BookScreenAppBar({super.key});

  static final _appBar = AppBar();

  @override
  Size get preferredSize => _appBar.preferredSize;

  // only deleting for good is asked: a deleted book can be restored
  void _confirmDeletePermanently(BuildContext context, Book book) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          LocaleKeys.delete_perm_question.tr(),
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          TextButton(
            onPressed: () {
              _deleteBookPermanently(book);
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: Text(
              LocaleKeys.delete.tr(),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  /// Deletes the book, or restores a deleted one, at once with an undo
  void _setDeleted(BuildContext context, Book book, bool deleted) {
    final id = book.id;
    if (id == null) return;
    Navigator.of(context).pop();

    // the book screen is left, the message is shown on the screen below
    bookCubit.setDeleted({id}, deleted).then((_) {
      snackbarKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          // the action is offered for a while, not until it's swiped away
          persist: false,
          duration: const Duration(seconds: 6),
          content: Text(
            (deleted ? LocaleKeys.book_deleted : LocaleKeys.book_restored).tr(),
          ),
          action: SnackBarAction(
            label: LocaleKeys.undo.tr(),
            onPressed: () => bookCubit.setDeleted({id}, !deleted),
          ),
        ));
    }, onError: (Object e) {
      snackbarKey.currentState?.showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    });
  }

  // the snackbar of a change just made isn't undone after the edit is
  // saved: the edit would put the change back
  void _openEdit(BuildContext context, Book book) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    context.read<EditBookCubit>().setBook(book);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AddBookScreen(editingExistingBook: true),
      ),
    );
  }

  _deleteBookPermanently(Book book) async {
    if (book.id != null) {
      await bookCubit.deleteBook(book.id!);
    }

    bookCubit.getDeletedBooks();
  }

  @override
  Widget build(BuildContext context) {
    final moreButtonOptions = [
      LocaleKeys.edit_book.tr(),
      LocaleKeys.duplicate_book.tr(),
    ];

    // Needed to add BlocBuilder because the status bar was changing
    // to different color then in BooksScreen
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, state) {
        final themeMode = (state as SetThemeState).themeMode;

        return AppBar(
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: themeMode == ThemeMode.system
                ? MediaQuery.platformBrightnessOf(context) == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark
                : themeMode == ThemeMode.dark
                    ? Brightness.light
                    : Brightness.dark,
          ),
          actions: [
            // editing is the most used action, not hidden in the menu
            BlocBuilder<CurrentBookCubit, Book>(
              builder: (context, state) {
                if (state.id == null || state.deleted) {
                  return const SizedBox();
                }

                return IconButton(
                  tooltip: LocaleKeys.edit_book.tr(),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _openEdit(context, state),
                );
              },
            ),
            BlocBuilder<CurrentBookCubit, Book>(
              builder: (context, state) {
                if (state.id == null || state.deleted) {
                  return const SizedBox();
                }

                return IconButton(
                  tooltip: (state.pinned
                          ? LocaleKeys.unpin_book
                          : LocaleKeys.pin_book)
                      .tr(),
                  icon: Icon(
                    state.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                  ),
                  onPressed: () {
                    final updated = state.copyWith(pinned: !state.pinned);
                    bookCubit.updateBook(updated);
                    context.read<CurrentBookCubit>().setBook(updated);
                  },
                );
              },
            ),
            BlocBuilder<CurrentBookCubit, Book>(
              builder: (context, state) {
                if (moreButtonOptions.length == 2) {
                  if (state.deleted == true) {
                    moreButtonOptions.add(LocaleKeys.restore_book.tr());
                    moreButtonOptions.add(
                      LocaleKeys.delete_permanently.tr(),
                    );
                  } else {
                    moreButtonOptions.add(LocaleKeys.delete_book.tr());
                  }
                }

                return PopupMenuButton<String>(
                  onSelected: (_) {},
                  itemBuilder: (_) {
                    return moreButtonOptions.map((String choice) {
                      return PopupMenuItem<String>(
                        value: choice,
                        child: Text(choice),
                        onTap: () async {
                          context.read<EditBookCubit>().setBook(state);

                          await Future.delayed(const Duration(
                            milliseconds: 0,
                          ));
                          if (!context.mounted) return;

                          if (choice == moreButtonOptions[0]) {
                            _openEdit(context, state);
                          } else if (choice == moreButtonOptions[1]) {
                            final cover = state.getCoverBytes();

                            context.read<EditBookCoverCubit>().setCover(cover);

                            final newBook = state.copyWith(
                              title:
                                  '${state.title} ${LocaleKeys.copy_book.tr()}',
                              readings: [],
                            );
                            newBook.id = null;
                            // none, not one of 0 in the average
                            newBook.rating = null;

                            context.read<EditBookCubit>().setBook(newBook);
                            context
                                .read<EditBookCubit>()
                                .setHasCover(cover != null);

                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const AddBookScreen(
                                  duplicatingBook: true,
                                ),
                              ),
                            );
                          } else if (choice == moreButtonOptions[2]) {
                            _setDeleted(context, state, !state.deleted);
                          } else if (choice == moreButtonOptions[3]) {
                            _confirmDeletePermanently(context, state);
                          }
                        },
                      );
                    }).toList();
                  },
                );
              },
            ),
          ],
        );
      },
    );
  }
}
