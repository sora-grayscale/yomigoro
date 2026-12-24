import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/ui/book_screen/widgets/category_chip.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/core/helpers/reading_moment.dart';
import 'package:openreads/core/helpers/status_change.dart';
import 'package:openreads/core/helpers/next_to_read.dart';
import 'package:openreads/ui/book_screen/widgets/finish_book_sheet.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/ui/book_screen/widgets/friends_with_book.dart';
import 'package:openreads/ui/book_screen/widgets/reading_progress_card.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/widgets/widgets.dart';
import 'package:openreads/ui/common/record_page.dart';
import 'package:openreads/ui/common/synopsis.dart';
import 'package:openreads/ui/similiar_books_screen/similiar_books_screen.dart';

class BookScreen extends StatelessWidget {
  const BookScreen({
    super.key,
    required this.heroTag,
  });

  final String heroTag;

  void _onLikeTap(BuildContext context, Book book) {
    book = book.copyWith(favourite: !book.favourite == true);

    bookCubit.updateBook(book);
    context.read<CurrentBookCubit>().setBook(book);
  }

  bool _isWanted(Book book) =>
      book.status == BookStatus.forLater && hasTag(book, wantTag);

  IconData? _decideStatusIcon(BookStatus? status) {
    if (status == BookStatus.read) {
      return Icons.done;
    } else if (status == BookStatus.inProgress) {
      return Icons.autorenew;
    } else if (status == BookStatus.forLater) {
      return Icons.timelapse;
    } else if (status == BookStatus.unfinished) {
      return Icons.not_interested;
    } else {
      return null;
    }
  }

  String _decideStatusText(BookStatus? status, BuildContext context) {
    if (status == BookStatus.read) {
      return LocaleKeys.book_status_finished.tr();
    } else if (status == BookStatus.inProgress) {
      return LocaleKeys.book_status_in_progress.tr();
    } else if (status == BookStatus.forLater) {
      return LocaleKeys.book_status_for_later.tr();
    } else if (status == BookStatus.unfinished) {
      return LocaleKeys.book_status_unfinished.tr();
    } else {
      return '';
    }
  }

  String? _decideChangeStatusText(BookStatus? status, BuildContext context) {
    if (status == BookStatus.read) {
      return LocaleKeys.read_again.tr();
    } else if (status == BookStatus.inProgress) {
      return LocaleKeys.finish_reading.tr();
    } else if (status == BookStatus.forLater) {
      return LocaleKeys.start_reading.tr();
    } else if (status == BookStatus.unfinished) {
      return LocaleKeys.start_reading.tr();
    } else {
      return null;
    }
  }

  void _setCurrentPage(BuildContext context, Book book, int page) {
    final updated = book.copyWith(currentPage: page);
    context.read<CurrentBookCubit>().setBook(updated);

    final pages = book.pages;
    if (pages == null || pages <= 0 || page < pages) {
      recordPage(context, book, page);
      return;
    }
    ReadingLog.savePage(book, page);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    // the last page, finishing the book is asked as it also asks the rating
    messenger.showSnackBar(SnackBar(
      // the action is offered for a while, not until it's swiped away
      persist: false,
      duration: const Duration(seconds: 6),
      content: Text(LocaleKeys.at_last_page.tr()),
      action: SnackBarAction(
        label: LocaleKeys.finish_reading.tr(),
        onPressed: () {
          // the book can have been edited or finished since, or left
          if (!context.mounted) return;
          final current = context.read<CurrentBookCubit>().state;
          if (current.id != updated.id ||
              current.status != BookStatus.inProgress) {
            return;
          }
          _changeStatusAction(context, BookStatus.inProgress, current);
        },
      ),
    ));
  }

  // the rating tapped on the stars, saved alone: the rest of the book can
  // have changed since (a cover that came, a reading started)
  Future<void> _setRating(BuildContext context, Book book, int? rating) async {
    final id = book.id;
    if (id == null || rating == book.rating) return;
    final currentBook = context.read<CurrentBookCubit>();
    if (currentBook.state.id == id) {
      // copyWith can't clear it
      final rated = currentBook.state.copyWith();
      rated.rating = rating;
      currentBook.setBook(rated);
    }
    await bookCubit.setRating(id, rating);
  }

  void _changeStatusAction(
    BuildContext context,
    BookStatus status,
    Book book,
  ) async {
    final Book changed;
    final String done;
    LoggedFinish? loggedFinish;

    int? nextId;
    if (status == BookStatus.inProgress) {
      final next = nextAfterFinish(book, bookCubit.allBooksNow ?? const [],
          now: DateTime.now());
      final choice = await FinishBookSheet.show(context, book, next);
      if (choice == null || !context.mounted) return;
      if (choice.openNext) nextId = next?.id;

      final current = context.read<CurrentBookCubit>().state;
      if (current.id != book.id || current.status != BookStatus.inProgress) {
        return;
      }
      book = current;

      // logged from the page it was at, before it's saved as finished
      // the book is saved as finished even if the screen was left or the
      // log couldn't be written
      try {
        loggedFinish = await ReadingLog.recordFinished(book);
      } catch (_) {
        loggedFinish = null;
      }
      changed = finishedBook(
        book,
        DateTime.now(),
        rating: choice.rating,
      );
      final count = FinishCount(
          bookCubit.allBooksNow ?? const [], changed, DateTime.now());
      done = [
        LocaleKeys.marked_finished.tr(),
        [
          LocaleKeys.finish_year.tr(args: ['${count.year}']),
          if (count.byAuthor > 1)
            LocaleKeys.finish_author
                .tr(args: [count.author!.name, '${count.byAuthor}']),
        ].join(' · '),
      ].join('\n');
    } else if (status == BookStatus.forLater ||
        status == BookStatus.unfinished) {
      changed = startedBook(book, DateTime.now());
      done = LocaleKeys.marked_started.tr();
    } else if (status == BookStatus.read) {
      // a new reading, the ones finished stay in the statistics
      changed = startedBook(book, DateTime.now());
      done = LocaleKeys.marked_reading_again.tr();
    } else {
      return;
    }

    try {
      await bookCubit.updateBook(changed);
    } catch (_) {
      if (loggedFinish != null) await ReadingLog.undoFinished(loggedFinish);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(LocaleKeys.internal_error.tr())));
      }
      return;
    }
    if (!context.mounted) return;
    final currentBook = context.read<CurrentBookCubit>();
    if (currentBook.state.id != book.id) return;
    currentBook.setBook(changed);

    // a tap by mistake is undone at once
    final before = book;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        // the action is offered for a while, not until it's swiped away
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(done),
        action: SnackBarAction(
          label: LocaleKeys.undo.tr(),
          onPressed: () async {
            // only what the change changed: e.g. a pin or a cover set
            // since is kept
            final now = before.id == null
                ? null
                : await bookCubit.repository.getBook(before.id!);
            if (now == null) return;
            final undone = undoneStatusChange(now, before);
            await bookCubit.updateBook(undone);
            if (loggedFinish != null) {
              await ReadingLog.undoFinished(loggedFinish);
            }
            if (currentBook.state.id == undone.id) {
              currentBook.setBook(undone);
            }
          },
        ),
      ));

    if (nextId == null) return;
    // The suggestion may have changed while the sheet was open.
    final candidate = await bookCubit.repository.getBook(nextId);
    if (!context.mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        currentBook.state.id != changed.id ||
        currentBook.state.status != BookStatus.read ||
        candidate == null ||
        candidate.deleted ||
        !isToRead(candidate)) {
      return;
    }
    currentBook.setBook(candidate);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => BookScreen(heroTag: 'after_finish_$nextId'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    return SelectableRegion(
      selectionControls: materialTextSelectionControls,
      focusNode: FocusNode(),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: const BookScreenAppBar(),
        body: BlocBuilder<CurrentBookCubit, Book>(
          builder: (context, state) {
            if (state.hasCover != true) {
              return SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(
                      height: mediaQuery.padding.top +
                          AppBar().preferredSize.height,
                    ),
                    // the cover is still coming, after the book was saved
                    ValueListenableBuilder<Set<int>>(
                      valueListenable: CoverFetcher.instance.pending,
                      builder: (context, pending, _) =>
                          pending.contains(state.id)
                              ? const LinearProgressIndicator(minHeight: 2)
                              : const SizedBox(height: 2),
                    ),
                    _buildDetails(state, context),
                  ],
                ),
              );
            }

            // body padding includes the app bar, the same as in CoverView
            final bodyMediaQuery = MediaQuery.of(context);

            return ParallaxCoverLayout(
              coverHeight: (bodyMediaQuery.size.height / 2.5) +
                  bodyMediaQuery.padding.top +
                  20,
              cover: Align(
                alignment: Alignment.topCenter,
                child: CoverView(
                  heroTag: heroTag,
                  book: state,
                ),
              ),
              child: _buildDetails(state, context),
            );
          },
        ),
      ),
    );
  }

  Column _buildDetails(Book state, BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // title is not in a card, it continues the cover sheet
        Padding(
          padding: const EdgeInsets.fromLTRB(25, 0, 25, 15),
          child: _buildTitleDetail(state),
        ),
        _buildCard(context, _buildStatusDetail(state, context)),
        if (state.status == BookStatus.inProgress)
          _buildCard(
            context,
            ReadingProgressCard(
              book: state,
              onChanged: (page) => _setCurrentPage(context, state, page),
              onPagesChanged: (pages) {
                final updated = state.copyWith(pages: pages);
                bookCubit.updateBook(updated);
                context.read<CurrentBookCubit>().setBook(updated);
              },
            ),
          ),
        // notes at pages, not on a book not saved yet, nor on one in the
        // trash that has none
        if (state.id != null &&
            (!state.deleted || BookMemos.of(state.id).isNotEmpty))
          _buildCard(context, BookMemosCard(book: state)),
        // what the reader wrote, then what others say of it
        _buildMyReviewDetail(state, context),
        _buildNotesDetail(state, context),
        _buildDescriptionDetail(state, context),
        FriendsWithBook(
          book: state,
          card: (child) => _buildCard(context, child),
        ),
        _buildCard(
          context,
          Column(
            children: [
              _buildBookFormatDetail(state),
              _buildPublisherDetail(state, context),
              _buildLabelDetail(state, context),
              _buildOriginalPublicationYearDetail(state),
              _buildPublicationYearDetail(state),
              _buildPagesDetail(state),
              _buildISBNDetail(state),
              _buildOLWorkIdDetail(state),
              _buildOLEditionIdDetail(state),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildEditDates(state),
        const SizedBox(height: 100),
      ],
    );
  }

  Widget _buildCard(BuildContext context, Widget child) {
    return Card.filled(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: child,
      ),
    );
  }

  BookDetailDateAddedUpdated _buildEditDates(Book state) {
    return BookDetailDateAddedUpdated(
      dateAdded: state.dateAdded,
      dateModified: state.dateModified,
    );
  }

  Widget _buildNotesDetail(Book state, BuildContext context) {
    return (state.notes != null && state.notes!.isNotEmpty)
        ? _buildCard(
            context,
            BookDetailLong(
              title: LocaleKeys.notes.tr(),
              text: state.notes!,
            ),
          )
        : const SizedBox();
  }

  Widget _buildMyReviewDetail(Book state, BuildContext context) {
    return (state.myReview != null && state.myReview!.isNotEmpty)
        ? _buildCard(
            context,
            BookDetailLong(
              title: LocaleKeys.my_review.tr(),
              text: state.myReview!,
            ),
          )
        : const SizedBox();
  }

  Widget _buildDescriptionDetail(Book state, BuildContext context) {
    return (state.description != null && state.description!.isNotEmpty)
        ? _buildCard(
            context,
            Synopsis(
              key: ValueKey('synopsis ${state.id}'),
              title: LocaleKeys.synopsis_book.tr(),
              text: state.description!,
              // it may tell what is still to be read, or was in the
              // volumes before
              folded: state.status == BookStatus.inProgress ||
                  (state.seriesInfo.volume ?? 1) > 1,
            ),
          )
        : const SizedBox();
  }

  Widget _buildOLWorkIdDetail(Book state) {
    return (state.olWorkId != null)
        ? BookDetail(
            title: LocaleKeys.ol_work_id.tr(),
            text: state.olWorkId ?? "",
          )
        : const SizedBox();
  }

  Widget _buildOLEditionIdDetail(Book state) {
    return (state.olEditionId != null)
        ? BookDetail(
            title: LocaleKeys.ol_edition_id.tr(),
            text: state.olEditionId ?? "",
          )
        : const SizedBox();
  }

  Widget _buildISBNDetail(Book state) {
    return (state.isbn != null)
        ? BookDetail(
            title: LocaleKeys.isbn.tr(),
            text: (state.isbn ?? "").toString(),
          )
        : const SizedBox();
  }

  Widget _buildPagesDetail(Book state) {
    return (state.pages != null)
        ? BookDetail(
            title: LocaleKeys.pages_uppercase.tr(),
            text: (state.pages ?? "").toString(),
          )
        : const SizedBox();
  }

  Widget _buildBookFormatDetail(Book state) {
    return BookDetail(
      title: LocaleKeys.book_format.tr(),
      text: state.bookFormat == BookFormat.audiobook
          ? LocaleKeys.book_format_audiobook.tr()
          : state.bookFormat == BookFormat.ebook
              ? LocaleKeys.book_format_ebook.tr()
              : state.bookFormat == BookFormat.hardcover
                  ? LocaleKeys.book_format_hardcover.tr()
                  : LocaleKeys.book_format_paperback.tr(),
    );
  }

  Widget _buildPublisherDetail(Book state, BuildContext context) {
    return (state.publisher != null)
        ? BookDetail(
            title: LocaleKeys.publisher.tr(),
            text: state.publisher ?? "",
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => SimiliarBooksScreen(
                  publisher: state.publisher,
                ),
              ),
            ),
          )
        : const SizedBox();
  }

  Widget _buildOriginalPublicationYearDetail(Book state) {
    return (state.originalPublicationYear != null)
        ? BookDetail(
            title: LocaleKeys.first_published.tr(),
            text: (state.originalPublicationYear ?? "").toString(),
          )
        : const SizedBox();
  }

  Widget _buildPublicationYearDetail(Book state) {
    return (state.publicationYear != null)
        ? BookDetail(
            title: LocaleKeys.enter_publication_year.tr(),
            // e.g. "2024-10" from NDL Search
            text: releaseDateOf(state),
          )
        : const SizedBox();
  }

  // e.g. "ジャンプ・コミックス" from NDL Search or openBD
  Widget _buildLabelDetail(Book state, BuildContext context) {
    final label = state.label;
    if (label == null || label.isEmpty) return const SizedBox();

    return BookDetail(
      title: LocaleKeys.label.tr(),
      text: label,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => SimiliarBooksScreen(label: label),
        ),
      ),
    );
  }

  BookTitleDetail _buildTitleDetail(Book state) {
    return BookTitleDetail(
      title: state.title.toString(),
      subtitle: state.subtitle,
      author: state.author.toString(),
      publicationYear: (state.publicationYear ?? "").toString(),
      // the category says manga already
      tags: tagsOf(state)
          .where(
              (e) => e != mangaTag || categoryOf(state) != BookCategory.manga)
          .toList(),
      category:
          state.id == null || state.deleted ? null : CategoryChip(book: state),
      bookType: state.bookFormat,
    );
  }

  BookStatusDetail _buildStatusDetail(Book state, BuildContext context) {
    return BookStatusDetail(
      book: state,
      // ほしい is a status of its own on the edit screen
      statusIcon: _isWanted(state)
          ? Icons.bookmark_border_rounded
          : _decideStatusIcon(state.status),
      statusText: _isWanted(state)
          ? LocaleKeys.book_status_wanted.tr()
          : _decideStatusText(
              state.status,
              context,
            ),
      onLikeTap: () => _onLikeTap(context, state),
      showChangeStatus: (state.status == BookStatus.read ||
          state.status == BookStatus.inProgress ||
          state.status == BookStatus.forLater ||
          state.status == BookStatus.unfinished),
      changeStatusText: _decideChangeStatusText(
        state.status,
        context,
      ),
      changeStatusAction: () {
        _changeStatusAction(
          context,
          state.status,
          state,
        );
      },
      showRatingAndLike: state.status == BookStatus.read,
      onRatingChanged: (rating) => _setRating(context, state, rating),
    );
  }
}
