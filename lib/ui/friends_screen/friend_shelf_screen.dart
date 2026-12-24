import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/common/on_resume.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_books.dart';
import 'package:openreads/ui/friends_screen/friend_layout.dart';
import 'package:openreads/ui/friends_screen/friends_screen.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';
import 'package:openreads/ui/statistics_screen/widgets/book_records.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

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
    FriendLayout.load();
  }

  /// When it is of, and how many books and works are on it
  String _summary(ReadingCard card) {
    int books(BookStatus status) =>
        card.books.where((e) => e.status == status).length;
    final read = books(BookStatus.read);
    final reading = books(BookStatus.inProgress);
    final seen = card.works.where((e) => e.viewed).length;
    return [
      LocaleKeys.card_as_of.tr(args: [shortDate(card.updatedAt)]),
      if (read > 0) '${LocaleKeys.books_finished.tr()}$read',
      if (reading > 0) '${LocaleKeys.books_in_progress.tr()}$reading',
      if (seen > 0) '${LocaleKeys.diary.tr()}$seen',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FriendsCubit, FriendsState>(
      builder: (context, state) {
        final card = state.cards[friendId];
        return Scaffold(
          appBar: AppBar(
            // beside the arrow, over what is under it
            titleSpacing: 0,
            title: Text(card?.fromName ?? ''),
            actions: [
              if (card != null &&
                  (card.books.isNotEmpty || card.works.isNotEmpty))
                const FriendLayoutButton(),
              for (final friend in state.friends)
                if (friend.friendId == friendId)
                  IconButton(
                    tooltip: LocaleKeys.open_friend_options.tr(),
                    icon: const Icon(Icons.info_outline_rounded),
                    onPressed: () =>
                        showFriendOptions(context, friend, onShelf: true),
                  ),
            ],
          ),
          body: card == null
              ? const SizedBox.shrink()
              : OnResume(
                  builder: (context) => _buildBody(context, state, card)),
        );
      },
    );
  }

  Widget _buildBody(
      BuildContext context, FriendsState state, ReadingCard card) {
    final works = card.works.isNotEmpty && (_works ?? card.books.isEmpty);
    return ValueListenableBuilder<bool>(
      valueListenable: FriendLayout.list,
      builder: (context, list, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text.rich(
              TextSpan(style: DiaryText(context).meta, children: [
                if (card.streak?.goesOn(DateTime.now()) ?? false)
                  ...friendStreak(context, card.streak!),
                TextSpan(text: _summary(card)),
              ]),
              semanticsLabel: [
                if (card.streak?.goesOn(DateTime.now()) ?? false)
                  LocaleKeys.streak_days.tr(args: ['${card.streak!.days}']),
                _summary(card),
              ].join('、'),
            ),
          ),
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
                ? FriendWorks(
                    name: card.fromName, works: card.works, list: list)
                : StreamBuilder<List<Book>>(
                    stream: bookCubit.allBooks,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return _buildList(context, card, snapshot.data!, list);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    ReadingCard card,
    List<Book> library,
    bool list,
  ) =>
      FriendBooks(
        name: card.fromName,
        books: card.books,
        list: list,
        library: library,
        onAdd: (book) => addFriendBookToWanted(context, book),
        onOpenMine: (book) => openShelfBook(context, book.id!, ''),
      );
}
