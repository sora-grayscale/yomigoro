import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'diary_record',
        onPressed: () => showEntrySheet(context),
        icon: const Icon(Icons.edit_rounded),
        label: Text(LocaleKeys.diary_record.tr()),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<DiaryFile>(
          valueListenable: Diary.current,
          builder: (context, diary, _) {
            if (diary.works.isEmpty) return _buildEmpty();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
    final works = {for (final work in diary.works) work['id']: work};
    final entries = diaryTimeline(diary.entries);
    final numbers = _viewingNumbers(entries);
    final rows = <Widget>[];
    String? heading;
    for (final entry in entries) {
      final date = entry['date'] as String? ?? '';
      final next = diaryDateHeading(context, date);
      if (next != heading) {
        heading = next;
        rows.add(_Heading(next));
      }
      rows.add(_EntryRow(
        entry: entry,
        work: works[entry['work_id']],
        number: numbers[entry['id']],
        onTap: () => _openWork(entry['work_id']),
      ));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: rows,
    );
  }

  /// Which viewing of its work each viewing is, the oldest the first
  Map<Object?, int> _viewingNumbers(List<DiaryRow> newestFirst) {
    final counts = <Object?, int>{};
    final numbers = <Object?, int>{};
    for (final entry in newestFirst.reversed) {
      if (entry['type'] != diaryViewing) continue;
      final count = (counts[entry['work_id']] ?? 0) + 1;
      counts[entry['work_id']] = count;
      numbers[entry['id']] = count;
    }
    return numbers;
  }

  Widget _buildWorks(DiaryFile diary) {
    String fold(Object? text) => text is String ? text.toLowerCase() : '';
    final typed = _filter.text.trim().toLowerCase();
    final summaries = {
      for (final work in diary.works)
        work['id']: Diary.summaryOf(work['id'] as String),
    };
    final works = [
      for (final work in diary.works)
        if (typed.isEmpty ||
            ['title', 'title_reading', 'original_title']
                .any((key) => fold(work[key]).contains(typed)))
          work
    ];
    // the last seen first, the unseen after them
    works.sort((a, b) {
      final sa = summaries[a['id']]!;
      final sb = summaries[b['id']]!;
      if (sa.unseen != sb.unseen) return sa.unseen ? 1 : -1;
      final byDate = (sb.lastDate ?? '').compareTo(sa.lastDate ?? '');
      if (byDate != 0) return byDate;
      return (a['title'] as String).compareTo(b['title'] as String);
    });

    final rows = <Widget>[];
    var unseenHeading = false;
    for (final work in works) {
      final summary = summaries[work['id']]!;
      if (summary.unseen && !unseenHeading) {
        unseenHeading = true;
        rows.add(_Heading(LocaleKeys.diary_unseen.tr()));
      }
      rows.add(ListTile(
        title: Text(work['title'] as String),
        subtitle: Text(workLine(context, work, summary)),
        trailing: summary.rating == null ? null : _Stars(summary.rating!),
        onTap: () => _openWork(work['id']),
      ));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: rows,
          ),
        ),
      ],
    );
  }
}

/// The year, the creators and how often a work was seen, in one line
String workLine(BuildContext context, DiaryRow work, DiarySummary summary) {
  return [
    if (work['year'] != null) '${work['year']}',
    if (work['creators'] is String) work['creators'] as String,
    if (summary.unseen)
      LocaleKeys.diary_unseen.tr()
    else
      LocaleKeys.diary_seen_times.tr(args: ['${summary.times}']),
    if (summary.lastDate != null)
      LocaleKeys.diary_last_seen
          .tr(args: [diaryDateText(context, summary.lastDate)]),
  ].join(' · ');
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars(this.rating);

  final int rating;

  @override
  Widget build(BuildContext context) {
    return RatingBarIndicator(
      rating: rating / 10,
      itemSize: 14,
      itemBuilder: (_, __) => Icon(
        Icons.star_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.work,
    required this.number,
    required this.onTap,
  });

  final DiaryRow entry;
  final DiaryRow? work;
  final int? number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = entry['type'];
    final known = type == diaryViewing || type == diaryNote;
    final date = entry['date'] as String? ?? '';
    final text = entry['text'] as String?;
    final rating = entry['rating'] as int?;
    final colors = Theme.of(context).colorScheme;

    return ListTile(
      enabled: known,
      onTap: onTap,
      leading: SizedBox(
        width: 40,
        child: Center(
          child: type == diaryNote
              ? Icon(Icons.chat_bubble_outline_rounded, color: colors.outline)
              : Text(
                  date.length == 10 ? '${int.parse(date.substring(8))}' : '—',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
        ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              work?['title'] as String? ?? '',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (number != null && number! > 1) ...[
            const SizedBox(width: 8),
            Text(
              LocaleKeys.diary_viewing_number.tr(args: ['$number']),
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: colors.primary),
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!known) Text(LocaleKeys.diary_unknown_entry.tr()),
          if (type == diaryNote) Text(LocaleKeys.diary_note.tr()),
          if (rating != null) _Stars(rating),
          if (text != null)
            Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
