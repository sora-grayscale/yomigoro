import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/wanted_screen/friend_recommendations_card.dart';
import 'package:openreads/ui/wanted_screen/new_volumes_card.dart';

/// The books with the tag ほしい, to buy. A bought book goes to 積読.
class WantedScreen extends StatelessWidget {
  const WantedScreen({super.key});

  List<Book> _wantedBooks(List<Book> books) {
    final wanted = books
        .where((e) => e.status == BookStatus.forLater && hasTag(e, wantTag))
        .toList();
    // the volumes of a series are together
    final keys = titleSortKeys(wanted, false);
    return wanted..sort((a, b) => keys[a]!.compareTo(keys[b]!));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: bookCubit.allBooks,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final library = snapshot.data!;
        final books = _wantedBooks(library);

        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
            8,
            // the body is behind the app bar of the home screen
            MediaQuery.of(context).padding.top + 8,
            8,
            100,
          ),
          // the new volumes and friends' picks first, then the books or
          // a hint
          itemCount: 2 + (books.isEmpty ? 1 : books.length),
          itemBuilder: (context, index) {
            if (index == 0) return NewVolumesCard(library: library);
            if (index == 1) {
              return FriendRecommendationsCard(library: library);
            }
            index--;
            if (books.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  LocaleKeys.no_wanted_books.tr(),
                  textAlign: TextAlign.center,
                ),
              );
            }
            return _WantedBookTile(book: books[index - 1]);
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
    final textTheme = Theme.of(context).textTheme;
    final cover = book.getCoverFile();
    final details = [
      book.author,
      book.label,
      releaseDateOf(book),
    ].whereType<String>().where((e) => e.isNotEmpty).join(' · ');

    return Card.filled(
      child: InkWell(
        borderRadius: BorderRadius.circular(cornerRadius),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 70,
                child: cover != null
                    ? Hero(
                        tag: _heroTag,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.file(cover, fit: BoxFit.cover),
                        ),
                      )
                    : const Icon(Icons.menu_book_outlined),
              ),
              const SizedBox(width: 12),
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
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => _markBought(context),
                child: Text(LocaleKeys.mark_bought.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
