import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';
import 'package:openreads/ui/friends_screen/card_sync_trigger.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_qr_screen.dart';
import 'package:openreads/ui/friends_screen/friend_shelf_screen.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';
import 'package:openreads/ui/friends_screen/friends_view.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:openreads/ui/statistics_screen/widgets/book_records.dart';

/// Friends' reading: what they read lately and the books they liked (#32)
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  // marked until the page is left, though they're seen now
  final _news = <String>{};
  bool _shown = true;
  // come back to, and not looked at for news yet
  bool _back = false;

  void _see(FriendsState state, List<FriendEvent> events) {
    final back = _back;
    _back = false;
    final news = state.news(events);
    if (news.isEmpty) return;
    _news.addAll(news);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<FriendsCubit>().see(events);
      // the news is at the top, not where the page was left
      final scroll = PrimaryScrollController.maybeOf(context);
      if (back && scroll != null && scroll.hasClients) scroll.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = KeptPages.shownOf(context);
    if (shown && !_shown) _back = true;
    if (!shown) _news.clear();
    _shown = shown;
    // the settings of the posters
    DiaryCovers.load();
    return BlocBuilder<CardSyncCubit, CardSyncState>(
      // the hourglasses and pull-to-refresh: not every step of a sync
      buildWhen: (a, b) =>
          a.enabled != b.enabled || a.friendPrekeys != b.friendPrekeys,
      builder: (context, sync) => BlocBuilder<FriendsCubit, FriendsState>(
        builder: (context, state) => StreamBuilder<List<Book>>(
          stream: bookCubit.allBooks,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final view = ValueListenableBuilder<DiaryFile>(
              valueListenable: Diary.current,
              // nothing is seen while another page is shown
              builder: (context, diary, _) => WhenShown(
                builder: (context) =>
                    _buildView(context, state, sync, snapshot.data!, diary),
              ),
            );
            return sync.enabled
                ? RefreshIndicator(
                    edgeOffset: MediaQuery.of(context).padding.top,
                    onRefresh: () => fetchCards(context),
                    child: view,
                  )
                : view;
          },
        ),
      ),
    );
  }

  Widget _buildView(BuildContext context, FriendsState state,
      CardSyncState sync, List<Book> books, DiaryFile diary) {
    final friends = state.friendCards;
    final mine = MyWorks(diary);
    final events = friendEvents(friends, DateTime.now());
    _see(state, events);

    return FriendsView(
      friends: state.friends,
      cards: state.cards,
      events: events,
      // a copy, to tell what is new from the time before
      news: {..._news},
      recommendations: recommendationsFor(friends, books, hidden: state.hidden),
      together: wantedTogether(diary, friends),
      mine: mine.like,
      covers: LibraryCovers(books),
      library: books,
      onOpenMine: (book) => openShelfBook(context, book.id!, ''),
      waitingForKey: waitingForKey(state, sync),
      nudge: _nudge(state, books),
      // the body is behind the app bar of the home screen
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 100,
      ),
      onSendCard: () => shareMyCard(context),
      onImport: () => importFriendCard(context),
      onAddFriend: () => openFriendQr(context),
      onOpenFriend: (friendId) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FriendShelfScreen(friendId: friendId),
        ),
      ),
      onFriendOptions: (friend) => showFriendOptions(context, friend),
      onAddToWanted: (book) => addFriendBookToWanted(context, book),
      onHide: (recommendation) =>
          context.read<FriendsCubit>().hide(recommendation.keys),
      onOpenMyWork: (id) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => WorkScreen(workId: id)),
      ),
      onOpenWork: (name, work) => showFriendWork(context, name, work),
    );
  }

  String? _nudge(FriendsState state, List<Book> books) {
    if (state.lastSharedAt == null) {
      return LocaleKeys.send_card_first.tr();
    }
    final finished = finishedCount(books) - state.sharedFinishedCount;
    return finished > 0
        ? LocaleKeys.send_card_nudge.tr(args: ['$finished'])
        : null;
  }
}

/// The friends whose key to receive cards isn't found, while cards are
/// exchanged automatically
Set<String> waitingForKey(FriendsState state, CardSyncState sync) => {
      if (sync.enabled)
        for (final friend in state.friends)
          if (friend.pubkey != null &&
              sync.friendPrekeys[friend.pubkey]?.publicKey.isNotEmpty != true)
            friend.friendId,
    };

void openFriendQr(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FriendQrScreen()),
    );

/// A friend's card and key, and removing them. From the friend's shelf
/// ([onShelf]) there's no link to it, and removing leaves it.
Future<void> showFriendOptions(
  BuildContext context,
  Friend friend, {
  bool onShelf = false,
}) {
  final cubit = context.read<FriendsCubit>();
  final sync = context.read<CardSyncCubit>().state;
  final card = cubit.state.cards[friend.friendId];
  final waiting = waitingForKey(cubit.state, sync).contains(friend.friendId);

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Text(friend.name.characters.isEmpty
                      ? '?'
                      : friend.name.characters.first),
                ),
                title: Text(friend.name, style: theme.textTheme.titleMedium),
                subtitle: Text([
                  if (card == null)
                    LocaleKeys.friend_waiting_card.tr()
                  else ...[
                    LocaleKeys.friend_finished_in_month.tr(args: [
                      DateFormat.MMM(Intl.getCurrentLocale())
                          .format(card.updatedAt.toLocal()),
                      '${finishedInCardMonth(card)}',
                    ]),
                    LocaleKeys.friend_books_count
                        .tr(args: ['${friend.bookCount}']),
                    LocaleKeys.card_as_of
                        .tr(args: [shortDate(friend.updatedAt)]),
                  ],
                ].join(' · ')),
              ),
              if (friend.pubkey != null)
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(LocaleKeys.friend_signed.tr()),
                ),
              if (waiting)
                ListTile(
                  leading: const Icon(Icons.hourglass_empty_rounded),
                  title: Text(LocaleKeys.friend_waiting_key.tr()),
                ),
              if (card != null && !onShelf)
                ListTile(
                  leading: const Icon(Icons.auto_stories_outlined),
                  title: Text(LocaleKeys.open_friend_shelf.tr()),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            FriendShelfScreen(friendId: friend.friendId),
                      ),
                    );
                  },
                ),
              ListTile(
                leading: Icon(Icons.person_remove_outlined,
                    color: theme.colorScheme.error),
                title: Text(
                  LocaleKeys.remove_friend.tr(),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                onTap: () async {
                  final navigator = Navigator.of(context);
                  Navigator.pop(sheetContext);
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      content: Text(LocaleKeys.remove_friend_question
                          .tr(args: [friend.name])),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(LocaleKeys.cancel.tr()),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(LocaleKeys.remove_friend.tr()),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await cubit.removeFriend(friend.friendId);
                    if (onShelf) navigator.pop();
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}
