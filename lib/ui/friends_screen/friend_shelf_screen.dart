import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friends_screen.dart';
import 'package:openreads/ui/friends_screen/friend_widgets.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';

/// The books and works on a friend's card, apart from mine
class FriendShelfScreen extends StatefulWidget {
  const FriendShelfScreen({super.key, required this.friendId});

  final String friendId;

  @override
  State<FriendShelfScreen> createState() => _FriendShelfScreenState();
}

class _FriendShelfScreenState extends State<FriendShelfScreen> {
  String get friendId => widget.friendId;

  // null until chosen: the books, unless there are only works
  bool? _works;

  @override
  void initState() {
    super.initState();
    DiaryCovers.load();
  }

  // the latest first
  static int _byDate(CardBook a, CardBook b) =>
      (b.finishDate ?? b.startDate ?? DateTime(0))
          .compareTo(a.finishDate ?? a.startDate ?? DateTime(0));

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FriendsCubit, FriendsState>(
      builder: (context, state) {
        final card = state.cards[friendId];
        return Scaffold(
          appBar: AppBar(
            title: Text(card?.fromName ?? ''),
            actions: [
              for (final friend in state.friends)
                if (friend.friendId == friendId)
                  IconButton(
                    tooltip: LocaleKeys.open_friend_options.tr(),
                    icon: const Icon(Icons.info_outline_rounded),
                    onPressed: () =>
                        showFriendOptions(context, friend, onShelf: true),
                  ),
            ],
            bottom: card != null
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(20),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(LocaleKeys.card_as_of
                          .tr(args: [shortDate(card.updatedAt)])),
                    ),
                  )
                : null,
          ),
          body: card == null
              ? const SizedBox.shrink()
              : _buildBody(context, state, card),
        );
      },
    );
  }

  Widget _buildBody(
      BuildContext context, FriendsState state, ReadingCard card) {
    final works = card.works.isNotEmpty && (_works ?? card.books.isEmpty);
    return Column(
      children: [
        // a card without works is as it was
        if (card.works.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  for (final works in [false, true])
                    ButtonSegment(
                      value: works,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          works
                              ? LocaleKeys.friend_works.tr()
                              : LocaleKeys.friend_books.tr(),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                    ),
                ],
                selected: {works},
                onSelectionChanged: (chosen) =>
                    setState(() => _works = chosen.first),
              ),
            ),
          ),
        Expanded(
          child: works
              ? FriendWorks(name: card.fromName, works: card.works)
              : StreamBuilder<List<Book>>(
                  stream: bookCubit.allBooks,
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return _buildList(context, state, card, snapshot.data!);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    FriendsState state,
    ReadingCard card,
    List<Book> library,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final keys = libraryKeys(library);
    final recommendations = recommendationsFor(
      [FriendCard(friendId: friendId, card: card)],
      library,
      hidden: state.hidden,
    );

    final sections = [
      MapEntry(
        LocaleKeys.books_in_progress.tr(),
        card.books.where((e) => e.status == BookStatus.inProgress),
      ),
      MapEntry(
        LocaleKeys.books_finished.tr(),
        card.books.where((e) => e.status == BookStatus.read),
      ),
      MapEntry(
        LocaleKeys.books_for_later.tr(),
        card.books.where((e) => e.status == BookStatus.forLater && !e.wanted),
      ),
      MapEntry(
        LocaleKeys.wanted_books.tr(),
        card.books.where((e) => e.status == BookStatus.forLater && e.wanted),
      ),
      MapEntry(
        LocaleKeys.books_unfinished.tr(),
        card.books.where((e) => e.status == BookStatus.unfinished),
      ),
    ];

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
          child: Text(text, style: textTheme.titleMedium),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 32),
      children: [
        if (recommendations.isNotEmpty) ...[
          header(LocaleKeys.friends_recommendations.tr()),
          for (final recommendation in recommendations)
            RecommendationTile(
              recommendation: recommendation,
              onHide: () =>
                  context.read<FriendsCubit>().hide(recommendation.keys),
            ),
        ],
        for (final section in sections)
          if (section.value.isNotEmpty) ...[
            header('${section.key}（${section.value.length}）'),
            for (final book in section.value.toList()..sort(_byDate))
              CardBookTile(
                book: book,
                trailing: matchKeys(book.book).any(keys.contains)
                    ? Tooltip(
                        message: LocaleKeys.friend_shelf_owned.tr(),
                        child: const Icon(Icons.check),
                      )
                    : IconButton(
                        tooltip: LocaleKeys.add_to_wanted.tr(),
                        onPressed: () => addFriendBookToWanted(context, book),
                        icon: const Icon(Icons.add_shopping_cart),
                      ),
              ),
          ],
      ],
    );
  }
}
