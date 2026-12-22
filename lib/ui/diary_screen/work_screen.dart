import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_next.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_cover_choice.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_going.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_edit_sheet.dart';

/// A work of the diary with its entries
class WorkScreen extends StatelessWidget {
  const WorkScreen({super.key, required this.workId});

  final String workId;

  Future<void> _delete(BuildContext context, DiaryRow work) async {
    final count = Diary.entriesOf(workId).length;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(LocaleKeys.diary_delete_work_confirm
            .tr(args: [work['title'] as String, '$count'])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.delete.tr()),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    // away first, so the screen isn't seen without its work
    Navigator.of(context).pop();
    final DiaryFile? deleted;
    try {
      deleted = await Diary.deleteWork(workId);
    } catch (error) {
      showDiarySnackBar(diaryErrorText(error));
      return;
    }
    showDiarySnackBar(LocaleKeys.diary_work_deleted.tr(),
        undo: deleted == null ? null : () => Diary.restore(deleted!));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DiaryFile>(
      valueListenable: Diary.current,
      builder: (context, _, __) {
        final work = Diary.work(workId);
        if (work == null) {
          // deleted from elsewhere, by an undo of its first record
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            final route = ModalRoute.of(context);
            if (route != null && route.isCurrent) {
              Navigator.of(context).pop();
            }
          });
          return Scaffold(appBar: AppBar());
        }
        final entries = diaryTimeline(Diary.entriesOf(workId));
        final summary = DiarySummary.of(entries);
        final wanted = diaryWanted([work], entries).isNotEmpty;
        // episodes aren't seeing it again
        final episodic = diaryEpisodic(work);
        final ordinals =
            episodic ? const <String, int>{} : diaryOrdinals(entries);
        final style = DiaryText(context);
        final textTheme = Theme.of(context).textTheme;

        // when it was first seen, unless the first viewing has no date
        String? first;
        for (final entry in entries.reversed) {
          if (entry['type'] == diaryViewing) {
            final date = entry['date'] as String? ?? '';
            if (date.isNotEmpty) first = date;
            break;
          }
        }
        final story = [
          if (first != null)
            (episodic ? LocaleKeys.diary_started : LocaleKeys.diary_first_seen)
                .tr(args: [diaryDateText(context, first)]),
          if (wanted) LocaleKeys.diary_want.tr(),
          if (summary.unseen) ...[
            if (!wanted) LocaleKeys.diary_unseen.tr()
          ] else if (episodic)
            LocaleKeys.diary_count.tr(args: ['${summary.times}'])
          else
            LocaleKeys.diary_times.tr(args: ['${summary.times}']),
          if (summary.rating != null) diaryRatingText(summary.rating!),
          if (Diary.shared.value && diaryHidden(work))
            LocaleKeys.diary_hidden.tr(),
        ].join(' · ');
        // kinds are told only when there are works of more than one
        final credits = diaryWorkLine(work,
            kind: diaryKindsOf(Diary.current.value.works).length > 1);

        // notes of the day of a viewing come after it, as on the
        // timeline; the gap of years before each viewing, from the one
        // newer than it
        final folded = diaryFoldedNotes(entries);
        final notesOf = <Object?, List<DiaryRow>>{};
        for (final entry in entries.reversed) {
          final viewing = folded[entry['id']];
          if (viewing != null) {
            notesOf.putIfAbsent(viewing, () => []).add(entry);
          }
        }
        final journal = <Widget>[];
        String? newer;
        for (final entry in entries) {
          final date = entry['date'] as String? ?? '';
          if (folded.containsKey(entry['id'])) continue;
          if (entry['type'] != diaryViewing) {
            journal.add(_JournalEntry(entry: entry));
            continue;
          }
          final gap = newer == null ? null : diaryGapText(newer, date);
          if (gap != null) journal.add(_Gap(gap));
          journal.add(_JournalEntry(
            entry: entry,
            ordinal: ordinals[entry['id']],
          ));
          for (final note in notesOf[entry['id']] ?? const <DiaryRow>[]) {
            journal.add(_JournalEntry(entry: note));
          }
          if (date.isNotEmpty) newer = date;
        }

        final next = diaryNext(work, Diary.entriesOf(workId), Diary.today());
        final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            // the page under it when scrolled, so the buttons stay read
            flexibleSpace: const _BarShade(),
            actions: [
              IconButton(
                tooltip: LocaleKeys.diary_edit_work.tr(),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showWorkEditSheet(context, work),
              ),
              PopupMenuButton<void>(
                itemBuilder: (_) => [
                  PopupMenuItem(
                    onTap: () => chooseDiaryCover(context, work),
                    child: Text(LocaleKeys.diary_cover_change.tr()),
                  ),
                  PopupMenuItem(
                    onTap: () => _delete(context, work),
                    child: Text(LocaleKeys.diary_delete_work.tr()),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Stack(
                children: [
                  Positioned.fill(child: DiaryCoverWash(work: work)),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, top + 8, 20, 24),
                    child: _Header(
                      cover: Tooltip(
                        message: LocaleKeys.diary_cover_open.tr(),
                        child: GestureDetector(
                          onTap: () => openDiaryCover(context, work),
                          child: Hero(
                            tag: 'cover $workId',
                            child: DiaryCoverImage(
                                work: work,
                                width: 120,
                                whenNone: const _AddCover()),
                          ),
                        ),
                      ),
                      text: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(work['title'] as String,
                              style: textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700, height: 1.3)),
                          for (final key in ['original_title', 'title_reading'])
                            if (work[key] is String)
                              Text(work[key] as String, style: style.meta),
                          if (credits.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(credits, style: textTheme.bodyMedium),
                            ),
                          const SizedBox(height: 8),
                          Text(story, style: style.accent),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (next.isNotEmpty) ...[
                          FilledButton.icon(
                            onPressed: () =>
                                recordNextPart(context, work, next),
                            icon: const Icon(Icons.check_rounded),
                            label: Text(
                                LocaleKeys.diary_next_watched.tr(args: [next])),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                showEntrySheet(context, work: work),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(LocaleKeys.diary_next_other.tr()),
                          ),
                        ] else
                          FilledButton.icon(
                            onPressed: () =>
                                showEntrySheet(context, work: work),
                            // episodes go on, films are seen again
                            icon: Icon(summary.unseen
                                ? Icons.check_rounded
                                : episodic
                                    ? Icons.add_rounded
                                    : Icons.replay_rounded),
                            label: Text(summary.unseen
                                ? LocaleKeys.diary_watched.tr()
                                : episodic
                                    ? LocaleKeys.diary_watched_more.tr()
                                    : LocaleKeys.diary_seen_again.tr()),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => showEntrySheet(context,
                              work: work, type: diaryNote),
                          icon: const Icon(Icons.chat_bubble_outline_rounded),
                          label: Text(LocaleKeys.diary_add_note.tr()),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => wanted
                              ? unwantDiaryWork(work)
                              : wantDiaryWork(work),
                          icon: Icon(wanted
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_add_outlined),
                          label: Text(wanted
                              ? LocaleKeys.diary_want_remove.tr()
                              : LocaleKeys.diary_want_add.tr()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    ...journal,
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

/// The cover with the text beside it, or under it when the text is large
class _Header extends StatelessWidget {
  const _Header({required this.cover, required this.text});

  final Widget cover;
  final Widget text;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [cover, const SizedBox(height: 16), text],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [cover, const SizedBox(width: 20), Expanded(child: text)],
    );
  }
}

/// On a cover made of the title, as a picture can be added by a tap
class _AddCover extends StatelessWidget {
  const _AddCover();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.add_a_photo_outlined, size: 20, color: Colors.white),
      ),
    );
  }
}

/// Behind the bar once the page is scrolled under it
class _BarShade extends StatelessWidget {
  const _BarShade();

  @override
  Widget build(BuildContext context) {
    final settings =
        context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final under = settings?.isScrolledUnder ?? false;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      color: Theme.of(context)
          .colorScheme
          .surface
          .withValues(alpha: under ? 0.94 : 0),
    );
  }
}

/// Years between two viewings, on the line of the journal
class _Gap extends StatelessWidget {
  const _Gap(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            child: Center(
              child: Container(
                  width: 2, height: 24, color: style.colors.outlineVariant),
            ),
          ),
          const SizedBox(width: 16),
          Text('— $text —', style: style.meta),
        ],
      ),
    );
  }
}

/// An entry on the line of the journal: when, which time, what was felt
class _JournalEntry extends StatelessWidget {
  const _JournalEntry({required this.entry, this.ordinal});

  final DiaryRow entry;
  final int? ordinal;

  /// An entry of a later version can't be edited here, only deleted
  Future<void> _deleteUnknown(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(LocaleKeys.diary_unknown_entry_delete.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.delete.tr()),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final DiaryRow? deleted;
    try {
      deleted = await Diary.deleteEntry(entry['id'] as String);
    } catch (error) {
      showDiarySnackBar(diaryErrorText(error));
      return;
    }
    showDiarySnackBar(LocaleKeys.diary_entry_deleted.tr(),
        undo: deleted == null ? null : () => Diary.save(entry: deleted!));
  }

  @override
  Widget build(BuildContext context) {
    final type = entry['type'];
    final known = type == diaryViewing || type == diaryNote;
    final style = DiaryText(context);
    final date = entry['date'] as String? ?? '';
    final viewing = type == diaryViewing;

    final label = [
      date.isEmpty
          ? LocaleKeys.diary_undated.tr()
          : diaryAboutText(context, date) ?? diaryDateText(context, date),
      if (viewing && ordinal != null)
        ordinal == 1
            ? LocaleKeys.diary_first.tr()
            : LocaleKeys.diary_ordinal.tr(args: ['$ordinal']),
      if (type == diaryNote) LocaleKeys.diary_note.tr(),
      if (!known) LocaleKeys.diary_unknown_entry.tr(),
    ].join(' · ');

    return InkWell(
      onTap: known
          ? () => showEntrySheet(context, entry: entry)
          : () => _deleteUnknown(context),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // the line of the journal, a dot at each viewing
            SizedBox(
              width: 12,
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  Container(
                    width: viewing ? 10 : 6,
                    height: viewing ? 10 : 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: viewing
                          ? style.colors.primary
                          : style.colors.outlineVariant,
                    ),
                  ),
                  Expanded(
                    child:
                        Container(width: 2, color: style.colors.outlineVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: viewing ? style.accent : style.meta),
                    if (entry['text'] is String)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child:
                            Text(entry['text'] as String, style: style.feeling),
                      ),
                    diaryMetaLine(context, entry),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
