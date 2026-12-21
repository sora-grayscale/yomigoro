import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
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
          if (summary.unseen)
            LocaleKeys.diary_unseen.tr()
          else if (episodic)
            LocaleKeys.diary_count.tr(args: ['${summary.times}'])
          else
            LocaleKeys.diary_times.tr(args: ['${summary.times}']),
          if (summary.rating != null) diaryRatingText(summary.rating!),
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

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(
                tooltip: LocaleKeys.diary_edit_work.tr(),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showWorkEditSheet(context, work),
              ),
              PopupMenuButton<void>(
                itemBuilder: (_) => [
                  PopupMenuItem(
                    onTap: () => _delete(context, work),
                    child: Text(LocaleKeys.diary_delete_work.tr()),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(work['title'] as String, style: textTheme.headlineSmall),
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
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => showEntrySheet(context, work: work),
                    // episodes go on, films are seen again
                    icon: Icon(
                        episodic ? Icons.add_rounded : Icons.replay_rounded),
                    label: Text(episodic
                        ? LocaleKeys.diary_watched_more.tr()
                        : LocaleKeys.diary_seen_again.tr()),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        showEntrySheet(context, work: work, type: diaryNote),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text(LocaleKeys.diary_add_note.tr()),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ...journal,
            ],
          ),
        );
      },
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
