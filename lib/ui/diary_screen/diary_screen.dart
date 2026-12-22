import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_calendar.dart';
import 'package:openreads/ui/diary_screen/diary_going.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/diary_wanted.dart';
import 'package:openreads/ui/diary_screen/diary_works.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _View { entries, calendar, works }

/// The 鑑賞 tab: entries newest first, a calendar of them, or the works
class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});

  // kept while the tab is closed and opened again
  static _View _view = _View.entries;

  /// Whether works are a wall of covers or a list, kept in the settings
  static final showGrid = ValueNotifier<bool>(true);
  static const _gridKey = 'diary_works_grid';

  static Future<void> _loadGrid() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      showGrid.value = prefs.getBool(_gridKey) ?? showGrid.value;
    } catch (_) {
      // the wall
    }
  }

  static Future<void> _setGrid(bool grid) async {
    showGrid.value = grid;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_gridKey, grid);
    } catch (_) {
      // so till the app closes
    }
  }

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final _filter = TextEditingController();
  // the kind the works are of, null for all; not kept
  String? _kind;

  @override
  void initState() {
    super.initState();
    DiaryCovers.load();
    DiaryScreen._loadGrid();
    DiaryScreen.showGrid.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DiaryScreen.showGrid.removeListener(_rebuild);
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
                  child: SegmentedButton<_View>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: _View.entries,
                        label: _segment(LocaleKeys.diary_entries.tr()),
                      ),
                      ButtonSegment(
                        value: _View.calendar,
                        label: _segment(LocaleKeys.diary_calendar.tr()),
                      ),
                      ButtonSegment(
                        value: _View.works,
                        label: _segment(LocaleKeys.diary_works.tr()),
                      ),
                    ],
                    selected: {DiaryScreen._view},
                    onSelectionChanged: (selected) => setState(
                      () => DiaryScreen._view = selected.first,
                    ),
                  ),
                ),
                const DiaryCoverQuestion(),
                Expanded(
                  child: DiaryScreen._view == _View.works
                      ? _buildWorks(diary)
                      : DiaryScreen._view == _View.calendar
                          ? DiaryCalendar(diary: diary, onOpenWork: _openWork)
                          : _buildTimeline(diary),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // on one line, the three of one size, where large text has no room
  Widget _segment(String label) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          textScaler:
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        ),
      );

  Widget _buildEmpty() {
    final diary = Diary.current.value;
    final wanted = diaryWanted(diary.works, diary.entries).length;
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
            const SizedBox(height: 4),
            // what was put there is under 作品, so it is shown
            if (wanted == 0)
              TextButton.icon(
                onPressed: () async {
                  await showWantSheet(context);
                  if (mounted && Diary.current.value.works.isNotEmpty) {
                    setState(() => DiaryScreen._view = _View.works);
                  }
                },
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: Text(LocaleKeys.diary_want_first.tr()),
              )
            else
              TextButton.icon(
                onPressed: () =>
                    setState(() => DiaryScreen._view = _View.works),
                icon: const Icon(Icons.bookmark_rounded, size: 18),
                label: Text(LocaleKeys.diary_want_see.tr(args: ['$wanted'])),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeline(DiaryFile diary) {
    final items = diaryItems(context, diary);
    // works whose entries were all deleted are under 作品
    if (items.isEmpty) return _buildEmpty();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return DiaryGoingRow(diary: diary, onOpen: _openWork);
        }
        final item = items[index - 1];
        if (item.heading != null) {
          return DiaryHeading(item.heading!,
              count: item.count, episodes: item.episodes);
        }
        return DiaryEntryItem(
          item: item,
          onOpenWork: () => _openWork(item.entry!['work_id']),
        );
      },
    );
  }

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
    final grid = DiaryScreen.showGrid.value;
    final wantedIds = diaryWanted(diary.works, diary.entries);
    final shown = <Object?>{};
    final seen = <Widget>[], unseen = <Widget>[];
    for (final id in diaryWorkOrder(diary.works, diary.entries)) {
      final work = byId[id]!;
      if (kind != null && diaryKind(work) != kind) continue;
      if (typed.isNotEmpty &&
          !['title', 'title_reading', 'original_title']
              .any((key) => diaryFold(work[key]).contains(typed))) {
        continue;
      }
      shown.add(id);
      final summary = DiarySummary.of(entriesOf[id] ?? const []);
      // above, in the queue; one seen before is among the seen too
      if (summary.unseen && wantedIds.contains(id)) continue;
      (summary.unseen ? unseen : seen).add(grid
          ? DiaryWorkTile(
              key: ValueKey(id),
              work: work,
              summary: summary,
              onTap: () => _openWork(id),
            )
          : DiaryWorkRow(
              key: ValueKey(id),
              work: work,
              summary: summary,
              // which kind it is goes without saying when only that is shown
              showKind: kinds.length > 1 && kind == null,
              onTap: () => _openWork(id),
            ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _filter,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: LocaleKeys.diary_filter_works.tr(),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: grid
                    ? LocaleKeys.diary_view_list.tr()
                    : LocaleKeys.diary_view_grid.tr(),
                icon: Icon(grid
                    ? Icons.view_agenda_outlined
                    : Icons.grid_view_rounded),
                onPressed: () => DiaryScreen._setGrid(!grid),
              ),
            ],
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
          child: LayoutBuilder(
            builder: (context, box) => CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: DiaryWantedRow(
                    works: [
                      for (final id in wantedIds)
                        if (shown.contains(id)) byId[id]!,
                    ],
                    // nothing to add while looking for something
                    filtered: typed.isNotEmpty || kind != null,
                    onOpen: _openWork,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
                diaryWorksSliver(context, seen, grid, box.maxWidth),
                if (unseen.isNotEmpty) ...[
                  SliverToBoxAdapter(
                      child: DiaryHeading(LocaleKeys.diary_unseen.tr())),
                  diaryWorksSliver(context, unseen, grid, box.maxWidth),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
