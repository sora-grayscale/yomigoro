import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/diary_works.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';

DiaryRow _row(SharedWork work, {required bool item}) => {
      'title': work.title,
      'kind': work.kind,
      if (work.year != null) 'year': work.year,
      if (item && work.wikidata != null)
        'external_ids': {'wikidata': work.wikidata},
    };

/// The poster of a friend's work. Looking for one tells the sites asked
/// what a friend watched, so it's only done once that was allowed, or for a
/// work that is in my diary too; else the cover is made of the title.
class FriendPoster extends StatelessWidget {
  const FriendPoster({
    super.key,
    required this.work,
    required this.width,
    this.mine,
  });

  final SharedWork work;
  final double width;

  /// The work in my diary. Its item is the one looked for then: what a card
  /// says is never taken for mine, as the title and year may be all alike.
  final DiaryRow? mine;

  DiaryRow _posterRow(bool allowed) {
    final ids = mine?['external_ids'];
    if (ids is Map && diaryItem(ids['wikidata']) != null) {
      return {..._row(work, item: false), 'external_ids': ids};
    }
    return {
      ..._row(work, item: allowed),
      if (allowed) DiaryCovers.ofFriend: true,
    };
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool?>(
        valueListenable: DiaryCovers.friends,
        builder: (context, allowed, _) => DiaryCoverImage(
          work: _posterRow(allowed == true),
          width: width,
        ),
      );
}

/// "春さんが観ました", or of a series, which is told from its first episode
/// on, that they are watching it
String friendWatched(String name, SharedWork work) =>
    (diaryEpisodic({'kind': work.kind})
            ? LocaleKeys.friend_watching
            : LocaleKeys.friend_watched)
        .tr(args: [name]);

/// Asks once whether posters of friends' works are looked for too, when
/// those of mine are
class FriendPosterQuestion extends StatelessWidget {
  const FriendPosterQuestion({super.key});

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return ListenableBuilder(
      listenable: Listenable.merge(
          [DiaryCovers.loaded, DiaryCovers.enabled, DiaryCovers.friends]),
      builder: (context, _) {
        if (!DiaryCovers.loaded.value ||
            DiaryCovers.enabled.value != true ||
            DiaryCovers.friends.value != null) {
          return const SizedBox.shrink();
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          decoration: BoxDecoration(
            color: style.colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(LocaleKeys.friend_posters_ask.tr(), style: style.title),
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 8),
                child: Text(LocaleKeys.friend_posters_note.tr(),
                    style: style.meta),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  children: [
                    TextButton(
                      onPressed: () => setFriendPosters(false),
                      child: Text(LocaleKeys.diary_covers_no.tr()),
                    ),
                    TextButton(
                      onPressed: () => setFriendPosters(true),
                      child: Text(LocaleKeys.diary_covers_yes.tr()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The works on a friend's card: those we both want to see, those they
/// want to, and those they watched
class FriendWorks extends StatelessWidget {
  const FriendWorks({
    super.key,
    required this.name,
    required this.works,
    this.list = false,
  });

  final String name;
  final List<SharedWork> works;

  /// Rows with all that is known, instead of a wall of posters
  final bool list;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DiaryFile>(
      valueListenable: Diary.current,
      builder: (context, diary, _) {
        final mine = MyWorks(diary);
        final both = <SharedWork>[], wanted = <SharedWork>[];
        for (final work in works) {
          if (!work.wanted) continue;
          (mine.wants(work) ? both : wanted).add(work);
        }
        final seen = [
          for (final work in works)
            if (work.viewed) work
        ];
        return LayoutBuilder(
          builder: (context, box) => CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: FriendPosterQuestion()),
              for (final part in [
                MapEntry(LocaleKeys.wanted_together.tr(), both),
                MapEntry(LocaleKeys.friend_wants.tr(args: [name]), wanted),
                MapEntry(LocaleKeys.friend_watched_works.tr(), seen),
              ])
                if (part.value.isNotEmpty) ...[
                  SliverToBoxAdapter(child: DiaryHeading(part.key, indent: 16)),
                  if (list)
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        childCount: part.value.length,
                        (context, index) => _WorkRow(
                          work: part.value[index],
                          mine: mine.like(part.value[index]),
                          seen: identical(part.value, seen),
                          onTap: () =>
                              showFriendWork(context, name, part.value[index]),
                        ),
                      ),
                    )
                  else
                    diaryWorksSliver(
                      context,
                      [
                        for (final work in part.value)
                          FriendWorkTile(
                            work: work,
                            mine: mine.like(work),
                            // of one seen and wanted again, told where it is
                            seen: identical(part.value, seen),
                            onTap: () => showFriendWork(context, name, work),
                          ),
                      ],
                      box.maxWidth,
                    ),
                ],
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        );
      },
    );
  }
}

/// A friend's work in a list: its kind and year too, and when they saw it
class _WorkRow extends StatelessWidget {
  const _WorkRow({
    required this.work,
    required this.mine,
    required this.seen,
    required this.onTap,
  });

  final SharedWork work;
  final DiaryRow? mine;
  final bool seen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final rating = seen ? work.rating : null;
    final date = seen ? work.date : null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            FriendPoster(work: work, width: 56, mine: mine),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(work.title,
                      style: style.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      diaryKindText(work.kind),
                      if (work.year != null) '${work.year}',
                    ].join(' · '),
                    style: style.meta,
                  ),
                  if (rating != null || date != null)
                    Text.rich(
                      TextSpan(children: [
                        if (rating != null)
                          TextSpan(
                              text: diaryRatingText(rating),
                              style: style.accent),
                        if (rating != null && date != null)
                          const TextSpan(text: ' · '),
                        if (date != null)
                          TextSpan(text: diaryDateText(context, date)),
                      ]),
                      style: style.meta,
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

/// A friend's work on their wall: its poster, title and their rating
class FriendWorkTile extends StatelessWidget {
  const FriendWorkTile({
    super.key,
    required this.work,
    required this.mine,
    required this.seen,
    required this.onTap,
  });

  final SharedWork work;
  final DiaryRow? mine;
  final bool seen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (_, box) =>
                  FriendPoster(work: work, width: box.maxWidth, mine: mine),
            ),
            const SizedBox(height: 6),
            Text(work.title,
                style: style.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            if (seen && work.rating != null)
              Text(diaryRatingText(work.rating!), style: style.accent),
          ],
        ),
      ),
    );
  }
}

/// A friend's work: what they thought of it by stars, what I did, and a way
/// to put it in my queue
Future<void> showFriendWork(BuildContext page, String name, SharedWork work) =>
    showModalBottomSheet<void>(
      context: page,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ValueListenableBuilder<DiaryFile>(
        valueListenable: Diary.current,
        builder: (context, diary, _) {
          final style = DiaryText(context);
          final mine = MyWorks(diary);
          final own = mine.like(work);
          final summary = own == null
              ? null
              : DiarySummary.of(
                  diary.entries.where((e) => e['work_id'] == own['id']));
          final wants = mine.wants(work);
          // perhaps this one, with a year or an item missing
          final alike = own != null
              ? null
              : diary.works.cast<DiaryRow?>().firstWhere(
                  (row) =>
                      (row!['year'] == null || work.year == null) &&
                      diaryFold(row['title']) == diaryFold(work.title) &&
                      (work.wikidata == null ||
                          sharedWorkOf(row).wikidata == null),
                  orElse: () => null);

          String line(String who, int? rating, String? date) => [
                who,
                if (rating != null) diaryRatingText(rating),
                if (date != null) diaryDateText(context, date),
              ].join(' · ');

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FriendPoster(work: work, width: 96, mine: own),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(work.title, style: style.heading),
                          Text(
                            [
                              diaryKindText(work.kind),
                              if (work.year != null) '${work.year}',
                            ].join(' · '),
                            style: style.meta,
                          ),
                          const SizedBox(height: 12),
                          if (work.viewed)
                            Text(
                              line(friendWatched(name, work), work.rating,
                                  work.date),
                              style: style.caption,
                            ),
                          if (work.wanted)
                            Text(
                              LocaleKeys.friend_wants_to_see.tr(args: [name]),
                              style: style.caption,
                            ),
                          if (summary != null && !summary.unseen)
                            Text(
                              line(LocaleKeys.friend_i_watched.tr(),
                                  summary.rating, summary.lastDate),
                              style: style.accent,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (alike != null) ...[
                  const SizedBox(height: 16),
                  Text(LocaleKeys.friend_work_alike.tr(), style: style.meta),
                ],
                const SizedBox(height: 20),
                if (wants)
                  FilledButton.tonalIcon(
                    onPressed: null,
                    icon: const Icon(Icons.bookmark_rounded),
                    label: Text(LocaleKeys.friend_work_wanted.tr()),
                  )
                else
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      wantFriendWork(own, work);
                    },
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(LocaleKeys.diary_want_add.tr()),
                  ),
                if (own != null || alike != null)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(page).push(MaterialPageRoute(
                        builder: (_) =>
                            WorkScreen(workId: (own ?? alike)!['id'] as String),
                      ));
                    },
                    child: Text(LocaleKeys.friend_work_open.tr()),
                  ),
              ],
            ),
          );
        },
      ),
    );

/// Puts a friend's work in my queue: [own] when it is in my diary, else a
/// new one of what the card says
Future<void> wantFriendWork(DiaryRow? own, SharedWork work) {
  if (own != null) return wantDiaryWork(own);
  final now = Diary.now();
  return wantDiaryWork({
    ..._row(work, item: true),
    'id': Diary.newId(),
    'created': now,
    'updated': now,
  });
}

/// The posters of what friends and I all want to see, side by side
class WantedTogetherRow extends StatelessWidget {
  const WantedTogetherRow({
    super.key,
    required this.together,
    required this.onOpen,
  });

  final List<WantedTogether> together;

  /// With the ID of the work in my diary
  final ValueChanged<String> onOpen;

  static const _width = 92.0;

  @override
  Widget build(BuildContext context) {
    if (together.isEmpty) return const SizedBox.shrink();
    final style = DiaryText(context);
    final caption = 6 + MediaQuery.textScalerOf(context).scale(38);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(LocaleKeys.wanted_together.tr(), style: style.title),
        ),
        SizedBox(
          height: _width * 1.5 + caption,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: together.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final each = together[index];
              return Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(diaryCoverRadius),
                  onTap: () => onOpen(each.work['id'] as String),
                  child: SizedBox(
                    width: _width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DiaryCoverImage(work: each.work, width: _width),
                        const SizedBox(height: 6),
                        Text(each.work['title'] as String,
                            style: style.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        Text(each.friends.join('・'),
                            style: style.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
