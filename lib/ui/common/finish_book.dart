import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/next_to_read.dart';
import 'package:openreads/core/helpers/reading_moment.dart';
import 'package:openreads/core/helpers/status_change.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/book_screen/widgets/finish_book_sheet.dart';

/// What is told of [finished]: how many books it makes this year and by
/// its author
String finishedText(Book finished) {
  final count =
      FinishCount(bookCubit.allBooksNow ?? const [], finished, DateTime.now());
  return [
    LocaleKeys.marked_finished.tr(),
    [
      LocaleKeys.finish_year.tr(args: ['${count.year}']),
      if (count.byAuthor > 1)
        LocaleKeys.finish_author
            .tr(args: [count.author!.name, '${count.byAuthor}']),
    ].join(' · '),
  ].join('\n');
}

/// [before] put back after its status was changed, only what the change
/// changed: e.g. a pin or a cover set since is kept. Null when it's gone.
Future<Book?> undoStatus(Book before, LoggedFinish? logged) async {
  final now =
      before.id == null ? null : await bookCubit.repository.getBook(before.id!);
  if (now == null) return null;
  final undone = undoneStatusChange(now, before);
  await bookCubit.updateBook(undone);
  if (logged != null) await ReadingLog.undoFinished(logged);
  return undone;
}

/// Finishes the book [id] from where it isn't open, e.g. the shelf: asks
/// the rating, and tells of it with an undo. [context] is one that stays,
/// as the row pressed is gone with the book.
Future<void> finishFromShelf(BuildContext context, int id) async {
  Future<Book?> reading() async {
    final book = await bookCubit.repository.getBook(id);
    return book == null || book.deleted || book.status != BookStatus.inProgress
        ? null
        : book;
  }

  // the book can be opened while it's told of
  final opened = context.read<CurrentBookCubit>();
  void show(Book book) {
    if (opened.state.id == id) opened.setBook(book);
  }

  final asked = await reading();
  if (asked == null || !context.mounted) return;
  final next = nextAfterFinish(asked, bookCubit.allBooksNow ?? const [],
      now: DateTime.now());
  final choice = await FinishBookSheet.show(context, asked, next);
  // it can have been changed while the sheet was open
  final book = choice == null ? null : await reading();
  if (choice == null || book == null) return;

  LoggedFinish? logged;
  try {
    // from the page it was at, before it's saved as finished; it is
    // finished even if the log couldn't be written
    logged = await ReadingLog.recordFinished(book);
  } catch (_) {}
  final changed = finishedBook(book, DateTime.now(), rating: choice.rating);
  final done = finishedText(changed);
  void tell(String text, [SnackBarAction? action]) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(text),
        action: action,
      ));
  }

  try {
    await bookCubit.updateBook(changed);
  } catch (_) {
    tell(LocaleKeys.internal_error.tr());
    try {
      if (logged != null) await ReadingLog.undoFinished(logged);
    } catch (_) {}
    return;
  }
  show(changed);
  tell(
    done,
    SnackBarAction(
      label: LocaleKeys.undo.tr(),
      onPressed: () async {
        final undone = await undoStatus(book, logged);
        if (undone != null) show(undone);
      },
    ),
  );

  if (!choice.openNext || next?.id == null) return;
  final toOpen = await bookCubit.repository.getBook(next!.id!);
  if (toOpen == null ||
      toOpen.deleted ||
      !isToRead(toOpen) ||
      !context.mounted) {
    return;
  }
  opened.setBook(toOpen);
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => BookScreen(heroTag: 'after_finish_${toOpen.id}'),
  ));
}
