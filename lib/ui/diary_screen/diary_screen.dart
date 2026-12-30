import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/ui/common/segments.dart';
import 'package:openreads/ui/common/swipe_pages.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_going.dart';
import 'package:openreads/ui/diary_screen/diary_import_action.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/diary_works.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The 鑑賞 tab: what was seen, by date or by work, and the queue to see
/// (観たい). The calendar of it is with the books, in the statistics.
class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});

  /// Whether the queue is shown, not the records; kept while the tab is
  /// closed and opened again. The button of the home screen goes by it.
  static final queue = ValueNotifier<bool>(false);

  /// Whether what is shown is filtered, for the home screen to end it with
  /// the back button; not kept
  static final filtering = ValueNotifier<bool>(false);

  /// Whether the records are a wall of the works, not a timeline, kept in
  /// the settings
  static final wall = ValueNotifier<bool>(false);
  static const _wallKey = 'diary_records_wall';

  static Future<void> _loadWall() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      wall.value = prefs.getBool(_wallKey) ?? wall.value;
    } catch (_) {
      // the timeline
    }
  }

  static Future<void> _setWall(bool on) async {
    wall.value = on;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_wallKey, on);
    } catch (_) {
      // so till the app closes
    }
  }

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final _filter = TextEditingController();
  bool get _filtering => DiaryScreen.filtering.value;
  // the kind shown, null for all; not kept
  String? _kind;

  @override
  void initState() {
    super.initState();
    DiaryCovers.load();
    DiaryScreen._loadWall();
    DiaryScreen.wall.addListener(_rebuild);
    DiaryScreen.queue.addListener(_rebuild);
    DiaryScreen.filtering.addListener(_onFiltering);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DiaryScreen.wall.removeListener(_rebuild);
    DiaryScreen.queue.removeListener(_rebuild);
    DiaryScreen.filtering.removeListener(_onFiltering);
    DiaryScreen.filtering.value = false;
    _filter.dispose();
    super.dispose();
  }

  // what is hidden doesn't filter
  void _onFiltering() {
    if (!mounted) return;
    setState(() {
      if (!_filtering) {
        _filter.clear();
        _kind = null;
      }
    });
  }

  void _toggleFilter() => DiaryScreen.filtering.value = !_filtering;

  void _openWork(Object? id, String from) =>
      openDiaryWork(context, id, from: from);

  @override
  Widget build(BuildContext context) {
    // the button to record is the home screen's, so the snack bars there
    // don't cover it
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ValueListenableBuilder<DiaryFile>(
          valueListenable: Diary.current,
          // built again when shown again, as the day may be another
          builder: (context, diary, _) => WhenShown(
            builder: (context) => LayoutBuilder(
              builder: (context, box) => _build(diary, box.maxHeight),
            ),
          ),
        ),
      ),
    );
  }

  Widget _build(DiaryFile diary, double height) {
    final queue = DiaryScreen.queue.value;
    final wall = DiaryScreen.wall.value;
    final still = MediaQuery.disableAnimationsOf(context);
    final wanted = diaryWanted(diary.works, diary.entries);
    final entriesOf = <Object?>{
      for (final entry in diary.entries) entry['work_id'],
    };
    final wantedIds = wanted.toSet();
    // one in the queue is there alone, unless something was written of it
    bool here(DiaryRow work, bool queue) => queue
        ? wantedIds.contains(work['id'])
        : !wantedIds.contains(work['id']) || entriesOf.contains(work['id']);
    // kinds are told only when there are works of more than one here
    List<String> kindsOf(bool queue) =>
        diaryKindsOf(diary.works.where((work) => here(work, queue)));
    String? kindOf(List<String> kinds) =>
        kinds.length > 1 && kinds.contains(_kind) ? _kind : null;
    final kinds = kindsOf(queue);
    // a kind no longer there isn't chosen again when it comes back; set
    // while building on purpose, as nothing else shows it
    _kind = kindOf(kinds);
    // the field is gone with the last work, and what was typed in it
    final typed = diary.works.isEmpty ? '' : diaryFold(_filter.text);
    // both sides are seen while one is swiped to
    Widget page(bool queue) {
      final kind = kindOf(kindsOf(queue));
      final filtered = typed.isNotEmpty || kind != null;
      final matching = !filtered
          ? diary.works
          : [
              for (final work in diary.works)
                if ((kind == null || diaryKind(work) == kind) &&
                    (typed.isEmpty ||
                        [
                          'title',
                          'title_reading',
                          'original_title'
                        ].any((key) => diaryFold(work[key]).contains(typed))))
                  work,
            ];
      final shown = [
        for (final work in matching)
          if (here(work, queue)) work,
      ];
      if (filtered && shown.isEmpty) {
        // looked for on the wrong side
        return _buildNone(queue, matching.length);
      }
      if (queue) return _buildQueue(shown, wanted, filtered);
      return wall
          ? _buildWall(diary, shown, wantedIds, filtered)
          : _buildTimeline(diary, shown, filtered);
    }

    final side = Segments<bool>(
      values: const [false, true],
      selected: queue,
      text: (queue) => queue
          ? [
              LocaleKeys.diary_want.tr(),
              if (wanted.isNotEmpty) '${wanted.length}',
            ].join(' ')
          : LocaleKeys.diary_entries.tr(),
      onSelected: (queue) => DiaryScreen.queue.value = queue,
    );
    final actions = [
      if (diary.works.isNotEmpty) ...[
        // the queue is a wall only, the buttons stay where they are
        Visibility(
          visible: !queue,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: IconButton(
            tooltip: wall
                ? LocaleKeys.diary_view_timeline.tr()
                : LocaleKeys.diary_view_works.tr(),
            icon: Icon(
                wall ? Icons.view_agenda_outlined : Icons.grid_view_rounded),
            onPressed: () => DiaryScreen._setWall(!wall),
          ),
        ),
        IconButton(
          tooltip: _filtering
              ? LocaleKeys.diary_filter_close.tr()
              : LocaleKeys.diary_filter.tr(),
          icon: Icon(
              _filtering ? Icons.search_off_rounded : Icons.search_rounded),
          onPressed: _toggleFilter,
        ),
      ],
      IconButton(
        tooltip: LocaleKeys.diary_import.tr(),
        icon: const Icon(Icons.file_open_outlined),
        onPressed: () => importDiaryWorks(context),
      ),
    ];

    return Column(
      children: [
        ConstrainedBox(
          // with large text and the keyboard up what is found is still
          // seen, and so are the answers of the question
          constraints:
              BoxConstraints(maxHeight: height * (_filtering ? 0.65 : 0.85)),
          child: SingleChildScrollView(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: LayoutBuilder(builder: (context, size) {
                  // with large words the buttons have a row of their own
                  final beside = size.maxWidth >=
                      180 + MediaQuery.textScalerOf(context).scale(130);
                  return beside
                      ? Row(children: [
                          Expanded(child: side),
                          const SizedBox(width: 4),
                          ...actions,
                        ])
                      : Column(children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: side,
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: actions,
                          ),
                        ]);
                }),
              ),
              if (_filtering && diary.works.isNotEmpty)
                _buildFilter(kinds)
              else
                const DiaryCoverQuestion(),
            ]),
          ),
        ),
        Expanded(
          child: SwipePages<bool>(
            values: const [false, true],
            selected: queue,
            onSelected: (queue) => DiaryScreen.queue.value = queue,
            builder: (context, queue) => AnimatedSwitcher(
              duration:
                  still ? Duration.zero : const Duration(milliseconds: 200),
              switchInCurve: Curves.easeOut,
              switchOutCurve: const Threshold(1),
              layoutBuilder: (child, _) => child ?? const SizedBox.shrink(),
              child: KeyedSubtree(
                key: ValueKey(queue
                    ? 'queue'
                    : wall
                        ? 'wall'
                        : 'timeline'),
                child: page(queue),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilter(List<String> kinds) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _filter,
              autofocus: true,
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
                suffixIcon: _filter.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: LocaleKeys.clear_field.tr(),
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () => setState(_filter.clear),
                      ),
              ),
            ),
          ),
          if (kinds.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: DiaryKindChips(
                all: true,
                kinds: kinds,
                chosen: _kind,
                onChosen: (kind) => setState(() => _kind = kind),
              ),
            ),
        ],
      );

  Widget _buildMessage(String text, {IconData? icon, List<Widget>? actions}) =>
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: 48, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
              ],
              Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (actions != null) ...[const SizedBox(height: 16), ...actions],
            ],
          ),
        ),
      );

  Widget _buildNone(bool queue, int elsewhere) => _buildMessage(
        LocaleKeys.diary_filter_none.tr(),
        actions: elsewhere == 0
            ? null
            : [
                FilledButton.tonal(
                  onPressed: () => DiaryScreen.queue.value = !queue,
                  child: Text((queue
                          ? LocaleKeys.diary_filter_in_records
                          : LocaleKeys.diary_filter_in_queue)
                      .tr(args: ['$elsewhere'])),
                ),
              ],
      );

  // no records: nothing at all, or only works to see
  Widget _buildEmpty() {
    final diary = Diary.current.value;
    final wanted = diaryWanted(diary.works, diary.entries).length;
    return _buildMessage(
      LocaleKeys.diary_empty.tr(),
      icon: Icons.movie_outlined,
      actions: [
        FilledButton.tonal(
          onPressed: () => showEntrySheet(context),
          child: Text(LocaleKeys.diary_record_first.tr()),
        ),
        const SizedBox(height: 4),
        if (wanted == 0)
          TextButton.icon(
            onPressed: () async {
              await showWantSheet(context);
              final diary = Diary.current.value;
              // what was put there is shown
              if (mounted &&
                  diaryWanted(diary.works, diary.entries).isNotEmpty) {
                DiaryScreen.queue.value = true;
              }
            },
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: Text(LocaleKeys.diary_want_first.tr()),
          )
        else
          TextButton.icon(
            onPressed: () => DiaryScreen.queue.value = true,
            icon: const Icon(Icons.bookmark_rounded, size: 18),
            label: Text(LocaleKeys.diary_want_see.tr(args: ['$wanted'])),
          ),
        TextButton.icon(
          onPressed: () => importDiaryWorks(context),
          icon: const Icon(Icons.file_open_outlined, size: 18),
          label: Text(LocaleKeys.diary_import.tr()),
        ),
      ],
    );
  }

  Widget _buildTimeline(DiaryFile diary, List<DiaryRow> shown, bool filtered) {
    final ids = {for (final work in shown) work['id']};
    final items = diaryItems(
      context,
      // the counts of the months are of what is shown
      filtered
          ? DiaryFile(shown, [
              for (final entry in diary.entries)
                if (ids.contains(entry['work_id'])) entry,
            ])
          : diary,
    );
    if (items.isEmpty) {
      return filtered
          ? _buildNone(false, 0)
          // works whose entries were all deleted are on the wall
          : _buildEmpty();
    }
    return ListView.builder(
      key: const PageStorageKey('diary timeline'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          // nothing to go on with while looking for something
          return filtered
              ? const SizedBox.shrink()
              : DiaryGoingRow(diary: diary, onOpen: _openWork);
        }
        final item = items[index - 1];
        if (item.heading != null) {
          return DiaryHeading(item.heading!,
              count: item.count, episodes: item.episodes);
        }
        return DiaryEntryItem(
          item: item,
          onOpenWork: () => _openWork(
              item.entry!['work_id'], DiaryEntryItem.tagOf(item.entry!)),
        );
      },
    );
  }

  Widget _tile(DiaryRow work, List<DiaryRow> entries) => DiaryWorkTile(
        key: ValueKey(work['id']),
        work: work,
        summary: DiarySummary.of(entries),
        onTap: () => _openWork(work['id'], DiaryWorkTile.tagOf(work)),
      );

  static Map<Object?, List<DiaryRow>> _entriesOf(DiaryFile diary) {
    final entriesOf = <Object?, List<DiaryRow>>{};
    for (final entry in diary.entries) {
      entriesOf.putIfAbsent(entry['work_id'], () => []).add(entry);
    }
    return entriesOf;
  }

  Widget _buildWall(DiaryFile diary, List<DiaryRow> shown, Set<String> wanted,
      bool filtered) {
    final byId = {for (final work in shown) work['id']: work};
    final entriesOf = _entriesOf(diary);
    final seen = <Widget>[], unseen = <Widget>[];
    for (final id in diaryWorkOrder(diary.works, diary.entries)) {
      final work = byId[id];
      if (work == null) continue;
      final entries = entriesOf[id] ?? const <DiaryRow>[];
      if (!DiarySummary.of(entries).unseen) {
        seen.add(_tile(work, entries));
        // one in the queue is there, unless something was written about it
      } else if (!wanted.contains(id) || entries.isNotEmpty) {
        unseen.add(_tile(work, entries));
      }
    }
    if (seen.isEmpty && unseen.isEmpty) {
      return filtered ? _buildNone(false, 0) : _buildEmpty();
    }
    return LayoutBuilder(
      builder: (context, box) => CustomScrollView(
        key: const PageStorageKey('diary wall'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (!filtered)
            SliverToBoxAdapter(
                child: DiaryGoingRow(diary: diary, onOpen: _openWork)),
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          diaryWorksSliver(context, seen, box.maxWidth),
          if (unseen.isNotEmpty) ...[
            SliverToBoxAdapter(
                child: DiaryHeading(LocaleKeys.diary_unseen.tr())),
            diaryWorksSliver(context, unseen, box.maxWidth),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }

  /// All of the queue, the last put there first
  Widget _buildQueue(List<DiaryRow> shown, List<String> wanted, bool filtered) {
    final byId = {for (final work in shown) work['id']: work};
    final entriesOf = _entriesOf(Diary.current.value);
    final tiles = [
      for (final id in wanted)
        if (byId[id] != null)
          _tile(byId[id]!, entriesOf[id] ?? const <DiaryRow>[]),
    ];
    if (tiles.isEmpty) {
      return filtered
          ? _buildNone(false, 0)
          : _buildMessage(
              LocaleKeys.diary_want_empty.tr(),
              icon: Icons.bookmark_add_outlined,
              actions: [
                FilledButton.tonal(
                  onPressed: () => showWantSheet(context),
                  child: Text(LocaleKeys.diary_want_first.tr()),
                ),
              ],
            );
    }
    return LayoutBuilder(
      builder: (context, box) => CustomScrollView(
        key: const PageStorageKey('diary queue'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          diaryWorksSliver(context, tiles, box.maxWidth),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }
}
