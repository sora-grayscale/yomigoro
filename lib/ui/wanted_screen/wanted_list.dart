import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/wanted_screen/friend_recommendations_card.dart';
import 'package:openreads/ui/wanted_screen/new_volumes_card.dart';

/// The books to buy: the pinned first, then by title
List<Book> wantedBooks(List<Book> books) {
  final wanted = books
      .where((e) => e.status == BookStatus.forLater && hasTag(e, wantTag))
      .toList();
  // the volumes of a series are together
  final keys = titleSortKeys(wanted, false);
  wanted.sort((a, b) => keys[a]!.compareTo(keys[b]!));
  return pinnedFirst(wanted, const {});
}

/// The books with the tag ほしい, to buy, on the shelf. A bought book goes
/// to 積読.
class WantedList extends StatelessWidget {
  const WantedList({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: bookCubit.allBooks,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final library = snapshot.data!;
        final books = wantedBooks(library);

        return ListView.builder(
          key: const PageStorageKey('wanted'),
          padding: const EdgeInsets.only(bottom: 100),
          // new volumes of what I read, my books, then what friends liked
          itemCount: 2 + (books.isEmpty ? 1 : books.length),
          itemBuilder: (context, index) {
            if (index == 0) return NewVolumesCard(library: library);
            if (index <= books.length) {
              return _WantedBookTile(book: books[index - 1]);
            }
            if (books.isEmpty && index == 1) {
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  LocaleKeys.no_wanted_books.tr(),
                  textAlign: TextAlign.center,
                ),
              );
            }
            return FriendRecommendationsCard(library: library);
          },
        );
      },
    );
  }
}

class _WantedBookTile extends StatelessWidget {
  const _WantedBookTile({required this.book});

  final Book book;

  String get _heroTag => 'wanted_${book.id}';

  void _open(BuildContext context) {
    context.read<CurrentBookCubit>().setBook(book);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => BookScreen(heroTag: _heroTag)),
    );
  }

  void _markBought(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    bookCubit.updateBook(boughtBook(book, DateTime.now()));

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      // the action is offered for a while, not until it's swiped away
      persist: false,
      duration: const Duration(seconds: 6),
      content: Text(LocaleKeys.moved_to_for_later.tr()),
      action: SnackBarAction(
        label: LocaleKeys.undo.tr(),
        onPressed: () => bookCubit.updateBook(book),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final details = [
      book.author,
      book.label,
      releaseDateOf(book),
    ].whereType<String>().where((e) => e.isNotEmpty).join(' · ');
    const width = 48.0;

    return InkWell(
      onTap: () => _open(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            SizedBox(
              width: width,
              height: width * 1.5,
              child: BookCover(
                book: book,
                heroTag: _heroTag,
                cacheWidth:
                    (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [book.title, book.subtitle]
                        .whereType<String>()
                        .where((e) => e.isNotEmpty)
                        .join(' '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style.title,
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.meta,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (book.pinned) ...[
              Icon(
                Icons.push_pin,
                size: 16,
                color: style.colors.primary,
                semanticLabel: LocaleKeys.pinned_mark.tr(),
              ),
              const SizedBox(width: 8),
            ],
            OutlinedButton(
              onPressed: () => _markBought(context),
              child: Text(LocaleKeys.mark_bought.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
