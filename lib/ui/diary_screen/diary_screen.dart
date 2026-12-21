import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';

/// The 鑑賞 tab: entries newest first, or the works
class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});

  // kept while the tab is closed and opened again
  static bool _showWorks = false;

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final _filter = TextEditingController();
  // the kind the works are of, null for all; not kept
  String? _kind;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  void _openWork(Object? id) {
    if (id is! String) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WorkScreen(workId: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // the button to record is the home screen's, so the snack bars there
    // don't cover it
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ValueListenableBuilder<DiaryFile>(
          valueListenable: Diary.current,
          builder: (context, diary, _) {
            if (diary.works.isEmpty) return _buildEmpty();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.timeline_rounded),
                        label: Text(LocaleKeys.diary_entries.tr()),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.movie_outlined),
                        label: Text(LocaleKeys.diary_works.tr()),
                      ),
                    ],
                    selected: {DiaryScreen._showWorks},
                    onSelectionChanged: (selected) => setState(
                      () => DiaryScreen._showWorks = selected.first,
                    ),
                  ),
                ),
                Expanded(
                  child: DiaryScreen._showWorks
                      ? _buildWorks(diary)
                      : _buildTimeline(diary),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.movie_outlined,
                size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              LocaleKeys.diary_empty.tr(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => showEntrySheet(context),
              child: Text(LocaleKeys.diary_record_first.tr()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeline(DiaryFile diary) {
    final items = _timelineItems(diary);
    // works whose entries were all deleted are under 作品
    if (items.isEmpty) return _buildEmpty();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        if (item.heading != null) {
          return _Heading(item.heading!,
              count: item.count, episodes: item.episodes);
        }
        return _EntryItem(
          item: item,
          onOpenWork: () => _openWork(item.entry!['work_id']),
        );
      },
    );
  }

  /// Headings with the count of viewings under them, and entries, the
  /// notes of a day folded under the viewing of that day
  List<_Item> _timelineItems(DiaryFile diary) {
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

    final items = <_Item>[];
    _Item? heading;
    for (final entry in entries) {
      if (folded.containsKey(entry['id'])) continue;
      final text = diaryDateHeading(context, entry['date'] as String?);
      if (heading == null || heading.heading != text) {
        heading = _Item(heading: text, count: 0);
        items.add(heading);
      }
      if (entry['type'] == diaryViewing) {
        heading.count = heading.count! + 1;
        if (_episodic(works[entry['work_id']])) heading.episodes = true;
      }
      items.add(_Item(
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

  static bool _episodic(DiaryRow? work) => work != null && diaryEpisodic(work);

  Widget _buildWorks(DiaryFile diary) {
    final typed = diaryFold(_filter.text);
    // kinds are told only when there are works of more than one
    final kinds = diaryKindsOf(diary.works);
    // a kind no longer there isn't chosen again when it comes back; set
    // while building on purpose, as nothing else shows it
    if (kinds.length < 2 || !kinds.contains(_kind)) _kind = null;
    final kind = _kind;
    final byId = {for (final work in diary.works) work['id']: work};
    final entriesOf = <Object?, List<DiaryRow>>{};
    for (final entry in diary.entries) {
      entriesOf.putIfAbsent(entry['work_id'], () => []).add(entry);
    }
    final rows = <Widget>[];
    var unseenHeading = false;
    for (final id in diaryWorkOrder(diary.works, diary.entries)) {
      final work = byId[id]!;
      if (kind != null && diaryKind(work) != kind) continue;
      if (typed.isNotEmpty &&
          !['title', 'title_reading', 'original_title']
              .any((key) => diaryFold(work[key]).contains(typed))) {
        continue;
      }
      final summary = DiarySummary.of(entriesOf[id] ?? const []);
      if (summary.unseen && !unseenHeading) {
        unseenHeading = true;
        rows.add(_Heading(LocaleKeys.diary_unseen.tr()));
      }
      rows.add(_WorkRow(
        work: work,
        summary: summary,
        // which kind it is goes without saying when only that is shown
        showKind: kinds.length > 1 && kind == null,
        onTap: () => _openWork(id),
      ));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _filter,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: LocaleKeys.diary_filter_works.tr(),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        if (kinds.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DiaryKindChips(
              all: true,
              kinds: kinds,
              chosen: kind,
              onChosen: (kind) => setState(() => _kind = kind),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 96),
            itemCount: rows.length,
            itemBuilder: (_, index) => rows[index],
          ),
        ),
      ],
    );
  }
}

class _Item {
  _Item({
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

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.count, this.episodes = false});

  final String text;
  final int? count;
  final bool episodes;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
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
class _EntryItem extends StatelessWidget {
  const _EntryItem({required this.item, required this.onOpenWork});

  final _Item item;
  final VoidCallback onOpenWork;

  @override
  Widget build(BuildContext context) {
    final entry = item.entry!;
    final type = entry['type'];
    final known = type == diaryViewing || type == diaryNote;
    final date = entry['date'] as String? ?? '';
    final text = entry['text'] as String?;
    final style = DiaryText(context);
    final locale = Localizations.localeOf(context).toString();
    final gutter = MediaQuery.textScalerOf(context).scale(36);

    return InkWell(
      // entries of a later version can't be edited here
      onTap: known ? () => showEntrySheet(context, entry: entry) : onOpenWork,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 20, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: gutter,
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
                  // the heading has the month or year, the day isn't known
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
            ),
            const SizedBox(width: 12),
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
          ],
        ),
      ),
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

/// A work of the list: its kind when told, title, year and creators, its
/// rating and how often it was seen
class _WorkRow extends StatelessWidget {
  const _WorkRow({
    required this.work,
    required this.summary,
    required this.showKind,
    required this.onTap,
  });

  final DiaryRow work;
  final DiarySummary summary;
  final bool showKind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final line = diaryWorkLine(work, kind: showKind);
    final locale = Localizations.localeOf(context).toString();
    final last = summary.lastDate;
    final trailing = [
      if (summary.rating != null) diaryRatingText(summary.rating!),
      // episodes aren't seeing it again
      if (diaryEpisodic(work) && summary.times > 0)
        LocaleKeys.diary_count.tr(args: ['${summary.times}'])
      else if (summary.times > 1)
        LocaleKeys.diary_times.tr(args: ['${summary.times}']),
    ].join(' · ');
    // the list is in the order of these
    final when = last == null
        ? null
        : last.length == 10
            ? DateFormat.yMd(locale).format(DateTime.parse(last))
            : diaryDateText(context, last);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(work['title'] as String, style: style.title),
                  if (line.isNotEmpty) Text(line, style: style.meta),
                ],
              ),
            ),
            if (trailing.isNotEmpty || when != null) ...[
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (trailing.isNotEmpty) Text(trailing, style: style.accent),
                  if (when != null) Text(when, style: style.meta),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
