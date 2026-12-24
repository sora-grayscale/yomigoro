import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

/// Headings with the count of viewings under them, and entries, the
/// notes of a day folded under the viewing of that day
List<DiaryItem> diaryItems(BuildContext context, DiaryFile diary) {
  final works = {for (final work in diary.works) work['id']: work};
  final entries = diaryTimeline(diary.entries);
  final ordinals = diaryOrdinals(diary.entries);

  final folded = diaryFoldedNotes(diary.entries);
  final notesOf = <Object?, List<DiaryRow>>{};
  // oldest first under their viewing, as they were written
  for (final entry in entries.reversed) {
    final viewing = folded[entry['id']];
    if (viewing != null) notesOf.putIfAbsent(viewing, () => []).add(entry);
  }

  final items = <DiaryItem>[];
  DiaryItem? heading;
  for (final entry in entries) {
    if (folded.containsKey(entry['id'])) continue;
    final text = diaryDateHeading(context, entry['date'] as String?);
    if (heading == null || heading.heading != text) {
      heading = DiaryItem(heading: text, count: 0);
      items.add(heading);
    }
    if (entry['type'] == diaryViewing) {
      heading.count = heading.count! + 1;
      if (_episodic(works[entry['work_id']])) heading.episodes = true;
    }
    items.add(DiaryItem(
      entry: entry,
      work: works[entry['work_id']],
      // episodes aren't seeing it again
      ordinal:
          _episodic(works[entry['work_id']]) ? null : ordinals[entry['id']],
      notes: notesOf[entry['id']] ?? const [],
    ));
  }
  return items;
}

bool _episodic(DiaryRow? work) => work != null && diaryEpisodic(work);

/// A heading of the timeline or an entry under it
class DiaryItem {
  DiaryItem({
    this.heading,
    this.count,
    this.entry,
    this.work,
    this.ordinal,
    this.notes = const [],
  });

  final String? heading;
  int? count;
  // whether episodes are counted, which aren't films (本)
  bool episodes = false;
  final DiaryRow? entry;
  final DiaryRow? work;
  final int? ordinal;
  final List<DiaryRow> notes;
}

/// A month, a year or none, and how many viewings it has
class DiaryHeading extends StatelessWidget {
  const DiaryHeading(this.text,
      {super.key, this.count, this.episodes = false, this.indent = 20});

  final String text;
  final int? count;
  final bool episodes;

  /// where the text below or the covers begin
  final double indent;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(indent, 24, indent, 8),
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          Text(text, style: style.heading),
          if (count != null && count! > 0)
            Text(
                (episodes
                        ? LocaleKeys.diary_count
                        : LocaleKeys.diary_month_count)
                    .tr(args: ['$count']),
                style: style.meta),
        ],
      ),
    );
  }
}

/// An entry of the timeline: the day at the left, the title, what was
/// felt, one line of details, and the notes of that day under it. An
/// entry of a month or a year has no day, under the heading that says it.
class DiaryEntryItem extends StatelessWidget {
  const DiaryEntryItem({
    super.key,
    required this.item,
    required this.onOpenWork,
    this.dated = true,
    this.sameDay = false,
    this.heroTag,
    this.flush = false,
  });

  final DiaryItem item;
  final VoidCallback onOpenWork;

  static String tagOf(DiaryRow entry) => 'entry ${entry['id']}';

  /// Whether the day is told, not where all are of one
  final bool dated;

  /// Tells the cover from that of the same entry elsewhere on the page
  final String? heroTag;

  /// Without a margin, where the page has one
  final bool flush;

  /// Under another of its day, which tells the day for both
  final bool sameDay;

  @override
  Widget build(BuildContext context) {
    final entry = item.entry!;
    final type = entry['type'];
    final known = type == diaryViewing || type == diaryNote;
    final date = entry['date'] as String? ?? '';
    final text = entry['text'] as String?;
    final style = DiaryText(context);

    return InkWell(
      // entries of a later version can't be edited here
      onTap: known ? () => showEntrySheet(context, entry: entry) : onOpenWork,
      child: Padding(
        padding: flush
            ? const EdgeInsets.symmetric(vertical: 10)
            : EdgeInsets.fromLTRB(dated ? 12 : 20, 10, 20, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (dated) ...[
              DiaryDay(sameDay ? '' : date),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // the title goes to the work, the rest edits the entry
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: onOpenWork,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: item.work?['title'] as String? ?? '',
                              style: style.title,
                            ),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Icon(Icons.chevron_right_rounded,
                                  size: 18,
                                  color: style.colors.onSurfaceVariant),
                            ),
                            if (item.ordinal != null && item.ordinal! > 1)
                              TextSpan(
                                text: ' ${LocaleKeys.diary_ordinal.tr(args: [
                                      '${item.ordinal}'
                                    ])}',
                                style: style.accent,
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  if (text != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        text,
                        style: style.feeling,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  diaryMetaLine(context, entry, before: [
                    if (type == diaryNote) LocaleKeys.diary_note.tr(),
                    if (!known) LocaleKeys.diary_unknown_entry.tr(),
                  ]),
                  for (final note in item.notes) _FoldedNote(note),
                ],
              ),
            ),
            if (item.work != null) ...[
              const SizedBox(width: 16),
              // beside the words, not over them: they are read first
              GestureDetector(
                onTap: onOpenWork,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: DiaryLanding(
                    entryId: entry['id'],
                    child: DiaryCoverHero(
                      tag: heroTag ?? tagOf(entry),
                      child: DiaryCoverImage(
                        work: item.work!,
                        // the words need the room when they are large
                        width: MediaQuery.textScalerOf(context).scale(1) > 1.5
                            ? 40
                            : 56,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The day of a row at its left, or that it isn't known; the heading has
/// the month or year. Only the room of it for ''.
class DiaryDay extends StatelessWidget {
  const DiaryDay(this.date, {super.key});

  final String date;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final locale = Localizations.localeOf(context).toString();
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(36),
      child: date.length == 10
          ? Column(
              children: [
                Text(
                  '${int.parse(date.substring(8))}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  DateFormat.E(locale).format(DateTime.parse(date)),
                  style: style.meta,
                ),
              ],
            )
          : date.isNotEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    LocaleKeys.diary_day_unknown.tr(),
                    style: style.meta,
                    textAlign: TextAlign.center,
                  ),
                )
              : null,
    );
  }
}

/// A note written on the day of a viewing, under it
class _FoldedNote extends StatelessWidget {
  const _FoldedNote(this.note);

  final DiaryRow note;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return GestureDetector(
      onTap: () => showEntrySheet(context, entry: note),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: style.colors.outlineVariant, width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(LocaleKeys.diary_note.tr(), style: style.meta),
            if (note['text'] is String)
              Text(
                note['text'] as String,
                style: style.feeling,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            diaryMetaLine(context, note),
          ],
        ),
      ),
    );
  }
}
