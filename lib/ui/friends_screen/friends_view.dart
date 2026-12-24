import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/common/on_resume.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_books.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';
import 'package:openreads/ui/statistics_screen/widgets/streak.dart';

/// The 友達 tab: friends, what they read lately and the books they liked.
/// Only data in and callbacks out, the screen wires it to the app.
class FriendsView extends StatefulWidget {
  const FriendsView({
    super.key,
    required this.friends,
    required this.cards,
    required this.events,
    this.news = const {},
    required this.recommendations,
    this.together = const [],
    this.mine = _none,
    required this.covers,
    this.library = const [],
    this.waitingForKey = const {},
    this.nudge,
    this.padding = EdgeInsets.zero,
    required this.onSendCard,
    required this.onImport,
    required this.onAddFriend,
    required this.onOpenFriend,
    required this.onFriendOptions,
    required this.onAddToWanted,
    required this.onHide,
    this.onOpenMine,
    this.onOpenMyWork,
    this.onOpenWork,
  });

  static DiaryRow? _none(SharedWork work) => null;

  final List<Friend> friends;
  final Map<String, ReadingCard> cards;
  final List<FriendEvent> events;

  /// The keys of the events not seen before
  final Set<String> news;
  final List<Recommendation> recommendations;

  /// What friends and I all want to see
  final List<WantedTogether> together;

  /// Whether a friend's work is in my diary too
  final DiaryRow? Function(SharedWork work) mine;
  final LibraryCovers covers;

  /// My books
  final List<Book> library;

  /// Friends whose key to receive cards isn't found
  final Set<String> waitingForKey;

  /// A reason to send my card, null for none
  final String? nudge;
  final EdgeInsets padding;

  final VoidCallback onSendCard;
  final VoidCallback onImport;
  final VoidCallback onAddFriend;
  final void Function(String friendId) onOpenFriend;
  final void Function(Friend friend) onFriendOptions;
  final void Function(CardBook book) onAddToWanted;
  final void Function(Recommendation recommendation) onHide;

  /// With my book that is the same as a friend's
  final ValueChanged<Book>? onOpenMine;

  /// With the ID of a work in my diary
  final void Function(String id)? onOpenMyWork;

  /// With the name of the friend
  final void Function(String name, SharedWork work)? onOpenWork;

  @override
  State<FriendsView> createState() => _FriendsViewState();
}

class _FriendsViewState extends State<FriendsView> {
  static const _blocks = 5;

  var _all = false;

  @override
  Widget build(BuildContext context) => OnResume(builder: _build);

  Widget _build(BuildContext context) {
    final digests = friendDigests(widget.events, widget.news);
    final byFriend = {for (final each in digests) each.friendId: each};
    final friends = {for (final each in widget.friends) each.friendId: each};
    // those who did something, then the quiet ones
    final order = [
      for (final digest in digests)
        if (friends.containsKey(digest.friendId)) friends[digest.friendId]!,
      for (final friend in widget.friends)
        if (!byFriend.containsKey(friend.friendId)) friend,
    ];
    final active = activeThisWeek(widget.cards, widget.events, DateTime.now());
    // a friend with news is never behind a press
    final shown = _all
        ? order.length
        : max(_blocks, digests.where((e) => e.isNew).length);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      children: [
        if (widget.friends.isEmpty)
          _Empty(onAddFriend: widget.onAddFriend, onImport: widget.onImport)
        else ...[
          if (widget.nudge != null)
            _Nudge(text: widget.nudge!, onSend: widget.onSendCard),
          if (active.length > 1)
            _ThisWeek([
              for (final friend in order)
                if (active.contains(friend.friendId)) friend,
            ]),
          for (final friend in order.take(shown))
            _FriendBlock(
              key: ValueKey(friend.friendId),
              friend: friend,
              digest: byFriend[friend.friendId],
              streak: widget.cards[friend.friendId]?.streak,
              news: widget.news,
              status: widget.cards[friend.friendId] == null
                  ? LocaleKeys.friend_waiting_card.tr()
                  : widget.waitingForKey.contains(friend.friendId)
                      ? LocaleKeys.friend_waiting_key.tr()
                      : null,
              covers: widget.covers,
              mine: widget.mine,
              onOpen: widget.cards[friend.friendId] == null
                  ? () => widget.onFriendOptions(friend)
                  : () => widget.onOpenFriend(friend.friendId),
              onOptions: () => widget.onFriendOptions(friend),
              onOpenItem: _open,
            ),
          if (order.length > shown)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: TextButton(
                  onPressed: () => setState(() => _all = true),
                  child: Text(LocaleKeys.show_more.tr()),
                ),
              ),
            ),
          WantedTogetherRow(
            together: widget.together,
            onOpen: (id) => widget.onOpenMyWork?.call(id),
          ),
          if (widget.recommendations.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(LocaleKeys.friends_recommendations.tr(),
                  style: DiaryText(context).title),
            ),
            RecommendationRow(
              recommendations: widget.recommendations,
              covers: widget.covers,
              named: true,
              onOpen: (recommendation) => showFriendBook(
                context,
                name: recommendation.from.join('・'),
                book: recommendation.book,
                // none of them is mine
                library: const [],
                covers: widget.covers,
                recommendation: recommendation,
                onAdd: widget.onAddToWanted,
                onHide: widget.onHide,
              ),
            ),
          ],
        ],
      ],
    );
  }

  void _open(FriendDigestItem item) {
    final event = item.first;
    if (event.work != null) {
      widget.onOpenWork?.call(event.name, event.work!);
      return;
    }
    void book(CardBook book) => showFriendBook(
          context,
          name: event.name,
          book: book,
          library: widget.library,
          covers: widget.covers,
          onAdd: widget.onAddToWanted,
          onOpenMine: widget.onOpenMine,
        );
    if (item.events.length == 1) return book(event.book!);
    showFriendSeries(
      context,
      series: CardSeries([for (final each in item.events) each.book!]),
      covers: widget.covers,
      keys: libraryKeys(widget.library),
      onOpen: book,
    );
  }
}

/// 今日, 昨日 or 3日前, and the date once that's long ago
String _since(DateTime date) {
  final now = DateTime.now();
  final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(date.year, date.month, date.day))
      .inDays;
  if (days <= 0) return LocaleKeys.diary_today.tr();
  if (days == 1) return LocaleKeys.diary_yesterday.tr();
  return days < 7
      ? LocaleKeys.friend_days_ago.tr(args: ['$days'])
      : shortDate(date);
}

/// Who read or saw something this week, in a line: no order among them, and
/// nobody missing is told of
class _ThisWeek extends StatelessWidget {
  const _ThisWeek(this.friends);

  final List<Friend> friends;

  static const _most = 5;

  @override
  Widget build(BuildContext context) {
    final faces = friends.take(_most).toList();
    const size = 28.0, step = 20.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(children: [
        ExcludeSemantics(
          child: SizedBox(
            width: size + step * (faces.length - 1),
            height: size,
            child: Stack(children: [
              for (var i = 0; i < faces.length; i++)
                Positioned(
                  left: step * i,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          width: 2,
                          color: Theme.of(context).scaffoldBackgroundColor),
                    ),
                    child: _Face(faces[i].name, radius: size / 2 - 2),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            LocaleKeys.friends_this_week.tr(args: ['${friends.length}']),
            style: DiaryText(context).meta,
          ),
        ),
      ]),
    );
  }
}

/// The first letter of a friend's name on a disc
class _Face extends StatelessWidget {
  const _Face(this.name, {required this.radius});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.secondaryContainer,
      foregroundColor: colors.onSecondaryContainer,
      child: Text(
        name.characters.isEmpty ? '?' : name.characters.first,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A friend and what they did lately: when, the covers and how many. The
/// name opens all there is of them.
class _FriendBlock extends StatelessWidget {
  const _FriendBlock({
    super.key,
    required this.friend,
    required this.digest,
    required this.streak,
    required this.news,
    required this.status,
    required this.covers,
    required this.mine,
    required this.onOpen,
    required this.onOptions,
    required this.onOpenItem,
  });

  final Friend friend;

  /// Null for a friend who did nothing lately
  final FriendDigest? digest;
  final SharedStreak? streak;
  final Set<String> news;

  /// What is waited for, null for nothing
  final String? status;
  final LibraryCovers covers;
  final DiaryRow? Function(SharedWork work) mine;
  final VoidCallback onOpen;
  final VoidCallback onOptions;
  final ValueChanged<FriendDigestItem> onOpenItem;

  static const _width = 64.0;

  String _counts(FriendDigest digest) => LocaleKeys.friend_recent.tr(args: [
        [
          for (final part in {
            FriendEventKind.finished: LocaleKeys.friend_recent_finished,
            FriendEventKind.started: LocaleKeys.friend_recent_started,
            FriendEventKind.watched: LocaleKeys.friend_recent_watched,
          }.entries)
            if (digest.count(part.key) > 0)
              part.value.tr(args: ['${digest.count(part.key)}']),
        ].join('・'),
      ]);

  @override
  Widget build(BuildContext context) {
    final digest = this.digest;
    final style = DiaryText(context);
    final line = digest == null
        ? status ?? LocaleKeys.friend_quiet.tr()
        : _counts(digest);
    final isNew = digest?.isNew ?? false;
    final streak = this.streak;
    final going = streak != null && streak.goesOn(DateTime.now());
    // not that there is nothing of them, as there is this
    final recent = streak != null && streak.inLastWeek(DateTime.now());
    final alone = recent && digest == null && status == null;
    final when = digest != null
        ? _since(digest.latest)
        : alone
            ? _since(streak.last)
            : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            header: true,
            label: [
              friend.name,
              if (isNew) LocaleKeys.friend_event_new.tr(),
              if (when != null) when,
              if (going) LocaleKeys.streak_days.tr(args: ['${streak.days}']),
              if (status != null) status!,
              if (line != status && !alone) line,
            ].join('、'),
            onTap: onOpen,
            onLongPress: onOptions,
            onLongPressHint: LocaleKeys.open_friend_options.tr(),
            excludeSemantics: true,
            child: InkWell(
              onTap: onOpen,
              onLongPress: onOptions,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _Face(friend.name, radius: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Flexible(
                              child: Text(
                                friend.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: style.title,
                              ),
                            ),
                            if (when != null)
                              Text(' · $when', maxLines: 1, style: style.meta),
                            if (isNew)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(left: 8),
                                decoration: BoxDecoration(
                                  color: style.colors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ]),
                          if (going || !alone)
                            Text.rich(TextSpan(style: style.meta, children: [
                              if (going)
                                ...friendStreak(context, streak, alone: alone),
                              if (!alone) TextSpan(text: line),
                            ])),
                        ],
                      ),
                    ),
                    if (status != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(Icons.hourglass_empty_rounded,
                            size: 16, color: style.colors.onSurfaceVariant),
                      ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded,
                        size: 20, color: style.colors.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
          if (digest != null) _strip(context, digest),
        ],
      ),
    );
  }

  Widget _strip(BuildContext context, FriendDigest digest) {
    // dots on all of them would tell nothing apart
    final marked =
        digest.isNew && digest.events.any((e) => !news.contains(e.key));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Builder(
        builder: (context) => SizedBox(
          height: _width * 1.5 + 4 + MediaQuery.textScalerOf(context).scale(18),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: digest.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) => _item(digest.items[index],
                marked && news.contains(digest.items[index].first.key)),
          ),
        ),
      ),
    );
  }

  Widget _item(FriendDigestItem item, bool isNew) {
    final event = item.first;
    final book = event.book;
    final work = event.work;
    final rating = book == null
        ? work!.rating
        : event.kind == FriendEventKind.finished
            ? book.rating
            : null;
    return FriendCover(
      cover: book != null
          ? FriendBookJacket(
              book: book,
              covers: covers,
              width: _width,
              marked: item.events.length > 1)
          : FriendPoster(work: work!, width: _width, mine: mine(work)),
      label: book == null
          ? '${work!.title}、${diaryKindText(work.kind)}'
          : cardSeriesLabel(
              CardSeries([for (final each in item.events) each.book!])),
      width: _width,
      volumes: item.events.length > 1 ? item.events.length : null,
      accent: (rating ?? 0) > 0 ? ratingText(rating!) : '',
      note: (rating ?? 0) > 0
          ? ''
          : (book == null
                  ? LocaleKeys.friend_seen
                  : event.kind == FriendEventKind.finished
                      ? LocaleKeys.books_finished
                      : LocaleKeys.books_in_progress)
              .tr(),
      isNew: isNew,
      onTap: () => onOpenItem(item),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAddFriend, required this.onImport});

  final VoidCallback onAddFriend;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.group_outlined,
              size: 56, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            LocaleKeys.friends_empty.tr(),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onAddFriend,
            icon: const Icon(Icons.qr_code_2_rounded),
            label: Text(LocaleKeys.add_friend_qr.tr()),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: onImport,
            icon: const Icon(Icons.download_rounded),
            label: Text(LocaleKeys.import_card.tr()),
          ),
        ],
      ),
    );
  }
}

/// A reason to send my card, in a line: friends are what is seen here
class _Nudge extends StatelessWidget {
  const _Nudge({required this.text, required this.onSend});

  final String text;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 16, right: 4, bottom: 4),
        child: Row(
          children: [
            Expanded(child: Text(text, style: DiaryText(context).meta)),
            TextButton(
              onPressed: onSend,
              child: Text(LocaleKeys.send.tr()),
            ),
          ],
        ),
      );
}
