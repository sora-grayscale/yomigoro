import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/friend_book_jacket.dart';
import 'package:openreads/ui/friends_screen/friend_widgets.dart';
import 'package:openreads/ui/friends_screen/friend_works.dart';

/// The 友達 tab: friends, what they read lately and the books they liked.
/// Only data in and callbacks out, the screen wires it to the app.
class FriendsView extends StatefulWidget {
  const FriendsView({
    super.key,
    required this.friends,
    required this.cards,
    required this.events,
    required this.recommendations,
    this.together = const [],
    this.mine = _none,
    required this.covers,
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
    this.onOpenMyWork,
    this.onOpenWork,
  });

  static DiaryRow? _none(SharedWork work) => null;

  final List<Friend> friends;
  final Map<String, ReadingCard> cards;
  final List<FriendEvent> events;
  final List<Recommendation> recommendations;

  /// What friends and I all want to see
  final List<WantedTogether> together;

  /// Whether a friend's work is in my diary too
  final DiaryRow? Function(SharedWork work) mine;
  final LibraryCovers covers;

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

  /// With the ID of a work in my diary
  final void Function(String id)? onOpenMyWork;

  /// With the name of the friend
  final void Function(String name, SharedWork work)? onOpenWork;

  @override
  State<FriendsView> createState() => _FriendsViewState();
}

class _FriendsViewState extends State<FriendsView> {
  static const _events = 8;
  static const _recommendations = 3;

  var _allEvents = false;
  var _allRecommendations = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final events = widget.events.take(_allEvents ? 30 : _events).toList();
    final recommendations = _allRecommendations
        ? widget.recommendations
        : widget.recommendations.take(_recommendations).toList();

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(text, style: DiaryText(context).title),
        );

    Widget more(String text, VoidCallback onPressed) => Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: TextButton(onPressed: onPressed, child: Text(text)),
          ),
        );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      children: [
        if (widget.friends.isEmpty)
          _Empty(onAddFriend: widget.onAddFriend, onImport: widget.onImport)
        else ...[
          if (widget.nudge != null)
            _Nudge(text: widget.nudge!, onSend: widget.onSendCard),
          _FriendRow(
            friends: widget.friends,
            cards: widget.cards,
            waitingForKey: widget.waitingForKey,
            onOpen: widget.onOpenFriend,
            onOptions: widget.onFriendOptions,
          ),
          WantedTogetherRow(
            together: widget.together,
            onOpen: (id) => widget.onOpenMyWork?.call(id),
          ),
          header(LocaleKeys.friends_activity.tr()),
          if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                LocaleKeys.no_friend_activity.tr(),
                style: textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final event in events)
            _EventTile(
              key: ObjectKey(event.work ?? event.book),
              event: event,
              covers: widget.covers,
              mine: event.work == null ? null : widget.mine(event.work!),
              onTap: () => event.work == null
                  ? widget.onOpenFriend(event.friendId)
                  : widget.onOpenWork?.call(event.name, event.work!),
            ),
          if (!_allEvents && widget.events.length > _events)
            more(LocaleKeys.show_more.tr(),
                () => setState(() => _allEvents = true)),
          if (widget.recommendations.isNotEmpty) ...[
            header(LocaleKeys.friends_recommendations.tr()),
            for (final recommendation in recommendations)
              RecommendationCard(
                key: ValueKey(recommendation.keys.join('\n')),
                recommendation: recommendation,
                covers: widget.covers,
                onAdd: () => widget.onAddToWanted(recommendation.book),
                onHide: () => widget.onHide(recommendation),
              ),
            if (!_allRecommendations &&
                widget.recommendations.length > _recommendations)
              more(LocaleKeys.show_all.tr(),
                  () => setState(() => _allRecommendations = true)),
          ],
        ],
      ],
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

class _Nudge extends StatelessWidget {
  const _Nudge({required this.text, required this.onSend});

  final String text;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = FilledButton(
      onPressed: onSend,
      child: Text(LocaleKeys.send.tr()),
    );
    return Card.filled(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        // with big text the button goes under the words, or the words
        // get a column a few letters wide
        child: MediaQuery.textScalerOf(context).scale(14) > 18
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4, right: 8),
                    child: Text(
                      text,
                      style: TextStyle(color: scheme.onSecondaryContainer),
                    ),
                  ),
                  Align(
                      alignment: AlignmentDirectional.centerEnd, child: button),
                ],
              )
            : Row(
                children: [
                  Icon(Icons.auto_stories_rounded,
                      color: scheme.onSecondaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(color: scheme.onSecondaryContainer),
                    ),
                  ),
                  const SizedBox(width: 8),
                  button,
                ],
              ),
      ),
    );
  }
}

/// Friends as a row of avatars, with their name only: counts side by
/// side would rank them
class _FriendRow extends StatelessWidget {
  const _FriendRow({
    required this.friends,
    required this.cards,
    required this.waitingForKey,
    required this.onOpen,
    required this.onOptions,
  });

  final List<Friend> friends;
  final Map<String, ReadingCard> cards;
  final Set<String> waitingForKey;
  final void Function(String friendId) onOpen;
  final void Function(Friend friend) onOptions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // a ratio even with Android 14's non-linear scaling
    final scale =
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 2.0);
    // the name grows with the text, the avatar doesn't; narrow enough
    // that the next friend peeks out, so the row looks scrollable
    final width = (72 * scale).clamp(72.0, 104.0);

    return SizedBox(
      height: 56 + 8 + 20 * scale + 16,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 2,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          itemCount: friends.length,
          itemBuilder: (context, index) {
            final friend = friends[index];
            final hasCard = cards[friend.friendId] != null;
            final waiting = !hasCard || waitingForKey.contains(friend.friendId);

            final status = !hasCard
                ? LocaleKeys.friend_waiting_card.tr()
                : waiting
                    ? LocaleKeys.friend_waiting_key.tr()
                    : null;

            return SizedBox(
              width: width,
              // one node: the name and what's missing, not the initial
              child: Semantics(
                button: true,
                label: status == null ? friend.name : '${friend.name}、$status',
                onLongPressHint: LocaleKeys.open_friend_options.tr(),
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: hasCard
                      ? () => onOpen(friend.friendId)
                      : () => onOptions(friend),
                  onLongPress: () => onOptions(friend),
                  child: Column(
                    children: [
                      Badge(
                        isLabelVisible: waiting,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        offset: const Offset(-2, -2),
                        label: Icon(
                          Icons.hourglass_empty_rounded,
                          size: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        child: CircleAvatar(
                          radius: 28,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          child: Text(
                            friend.name.characters.isEmpty
                                ? '?'
                                : friend.name.characters.first,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        friend.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A friend started or finished a book, or watched a work: who first, then
/// what
class _EventTile extends StatelessWidget {
  const _EventTile({
    super.key,
    required this.event,
    required this.covers,
    required this.mine,
    required this.onTap,
  });

  final FriendEvent event;
  final LibraryCovers covers;
  final DiaryRow? mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = event.book;
    final work = event.work;
    final action = work != null
        ? friendWatched(event.name, work)
        : (event.kind == FriendEventKind.finished
                ? LocaleKeys.friend_finished
                : LocaleKeys.friend_started)
            .tr(args: [event.name]);
    final line = book != null
        ? book.author
        : [
            diaryKindText(work!.kind),
            if (work.year != null) '${work.year}',
            if (work.rating != null) diaryRatingText(work.rating!),
          ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (book != null)
              FriendBookJacket(book: book, covers: covers)
            else
              FriendPoster(work: work!, width: 40, mine: mine),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$action · ${shortDate(event.date)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    book != null ? cardBookTitle(book) : work!.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (line.isNotEmpty)
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A book friends liked, with a button to add it to my wanted books
class RecommendationCard extends StatelessWidget {
  const RecommendationCard({
    super.key,
    required this.recommendation,
    required this.covers,
    required this.onAdd,
    required this.onHide,
    this.margin = const EdgeInsets.fromLTRB(16, 4, 16, 4),
  });

  final Recommendation recommendation;
  final LibraryCovers covers;
  final VoidCallback onAdd;
  final VoidCallback onHide;
  final EdgeInsets margin;

  String get _title {
    final volume = recommendation.book.book.seriesInfo.volume;
    return recommendation.isSeries && volume != null
        ? LocaleKeys.recommend_series_from.tr(args: [
            recommendation.title,
            volume == volume.roundToDouble() ? '${volume.toInt()}' : '$volume',
          ])
        : recommendation.title;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = recommendation.book;
    final details = [
      book.author,
      if (recommendation.rating > 0) ratingText(recommendation.rating),
    ].where((e) => e.isNotEmpty).join(' · ');

    return Card.filled(
      margin: margin,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FriendBookJacket(book: book, covers: covers, width: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  Text(
                    LocaleKeys.recommended_by
                        .tr(args: [recommendation.from.join('・')]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(LocaleKeys.add_to_wanted.tr()),
                  ),
                ],
              ),
            ),
            PopupMenuButton<void>(
              itemBuilder: (_) => [
                PopupMenuItem<void>(
                  onTap: onHide,
                  child: Text(LocaleKeys.not_interested.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
