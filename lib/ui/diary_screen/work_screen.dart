import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_screen.dart';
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
        final entries = Diary.entriesOf(workId);
        final summary = DiarySummary.of(entries);
        final textTheme = Theme.of(context).textTheme;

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
              for (final key in ['title_reading', 'original_title'])
                if (work[key] is String)
                  Text(work[key] as String, style: textTheme.bodyMedium),
              const SizedBox(height: 8),
              Text(workLine(context, work, summary),
                  style: textTheme.bodyMedium),
              if (summary.rating != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: RatingBarIndicator(
                    rating: summary.rating! / 10,
                    itemSize: 20,
                    itemBuilder: (_, __) => Icon(
                      Icons.star_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => showEntrySheet(context, work: work),
                      icon: const Icon(Icons.replay_rounded),
                      label: Text(LocaleKeys.diary_seen_again.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          showEntrySheet(context, work: work, type: diaryNote),
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: Text(LocaleKeys.diary_add_note.tr()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (final entry in entries) _EntryCard(entry: entry),
            ],
          ),
        );
      },
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});

  final DiaryRow entry;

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
    final rating = entry['rating'] as int?;
    final textTheme = Theme.of(context).textTheme;
    final details = [
      for (final key in ['part', 'place', 'with_whom'])
        if (entry[key] is String) entry[key] as String
    ];

    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: known
            ? () => showEntrySheet(context, entry: entry)
            : () => _deleteUnknown(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  diaryDateText(context, entry['date'] as String?),
                  if (type == diaryNote) LocaleKeys.diary_note.tr(),
                  if (!known) LocaleKeys.diary_unknown_entry.tr(),
                ].join(' · '),
                style: textTheme.labelLarge,
              ),
              if (rating != null)
                RatingBarIndicator(
                  rating: rating / 10,
                  itemSize: 18,
                  itemBuilder: (_, __) => Icon(
                    Icons.star_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              if (entry['text'] is String)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child:
                      Text(entry['text'] as String, style: textTheme.bodyLarge),
                ),
              if (details.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(details.join(' · '), style: textTheme.bodySmall),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
