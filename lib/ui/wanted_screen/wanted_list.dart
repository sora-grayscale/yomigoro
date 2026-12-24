import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/books_screen/widgets/book_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/wanted_screen/friend_recommendations_card.dart';
import 'package:openreads/ui/wanted_screen/new_volumes_card.dart';

/// The books to buy, each with a button for when it's bought: it goes to
/// 積読
class WantedList extends StatefulWidget {
  const WantedList({super.key, required this.books, this.top});

  /// In their order
  final List<Book> books;

  /// Above the books
  final Widget? top;

  @override
  State<WantedList> createState() => _WantedListState();
}

class _WantedListState extends State<WantedList>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return CustomScrollView(slivers: [
      if (widget.top != null) SliverToBoxAdapter(child: widget.top),
      const WantedHeader(),
      if (widget.books.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(LocaleKeys.no_wanted_books.tr(),
                textAlign: TextAlign.center),
          ),
        ),
      SliverList.builder(
        itemCount: widget.books.length,
        itemBuilder: (_, i) => _WantedBookTile(book: widget.books[i]),
      ),
      const WantedFooter(),
    ]);
  }
}

/// The new volumes of what I read
class WantedHeader extends StatelessWidget {
  const WantedHeader({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
      child: _withLibrary((library) => NewVolumesCard(library: library)));
}

/// What friends liked
class WantedFooter extends StatelessWidget {
  const WantedFooter({super.key});

  @override
  Widget build(BuildContext context) => SliverPadding(
        // the last clear of the button to add
        padding: const EdgeInsets.only(bottom: 100),
        sliver: SliverToBoxAdapter(
            child: _withLibrary(
                (library) => FriendRecommendationsCard(library: library))),
      );
}

Widget _withLibrary(Widget Function(List<Book> library) build) =>
    StreamBuilder<List<Book>>(
      stream: bookCubit.allBooks,
      builder: (context, snapshot) =>
          snapshot.hasData ? build(snapshot.data!) : const SizedBox.shrink(),
    );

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
