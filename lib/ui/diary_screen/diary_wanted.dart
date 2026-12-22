import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/diary_works.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';

/// The queue to see (観たい) above the works: its covers in a row, a way to
/// add one first, and to all of them
class DiaryWantedRow extends StatelessWidget {
  const DiaryWantedRow({
    super.key,
    required this.works,
    required this.filtered,
    required this.onOpen,
  });

  final List<DiaryRow> works;
  final bool filtered;
  final ValueChanged<Object?> onOpen;

  static const _width = 92.0;

  @override
  Widget build(BuildContext context) {
    if (works.isEmpty) {
      if (filtered) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: TextButton.icon(
            onPressed: () => showWantSheet(context),
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: Text(LocaleKeys.diary_want_first.tr()),
          ),
        ),
      );
    }
    final style = DiaryText(context);
    final caption = 6 + MediaQuery.textScalerOf(context).scale(20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: LocaleKeys.diary_want.tr(), style: style.heading),
                  TextSpan(text: '  ${works.length}', style: style.meta),
                ])),
              ),
              if (!filtered)
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WantedScreen()),
                  ),
                  child: Text(LocaleKeys.diary_want_all.tr()),
                ),
            ],
          ),
        ),
        SizedBox(
          height: _width * 1.5 + caption,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: works.length + (filtered ? 0 : 1),
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (!filtered && index == 0) return _add(context);
              return _tile(context, works[index - (filtered ? 0 : 1)]);
            },
          ),
        ),
      ],
    );
  }

  Widget _add(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      child: Tooltip(
        message: LocaleKeys.diary_want_first.tr(),
        child: Material(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(diaryCoverRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(diaryCoverRadius),
            onTap: () => showWantSheet(context),
            child: SizedBox(
              width: _width * 0.6,
              height: _width * 1.5,
              child: Icon(Icons.add_rounded, color: colors.primary),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, DiaryRow work) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(diaryCoverRadius),
        onTap: () => onOpen(work['id']),
        child: SizedBox(
          width: _width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DiaryCoverImage(work: work, width: _width),
              const SizedBox(height: 6),
              Flexible(
                child: Text(
                  work['title'] as String,
                  style: DiaryText(context).caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// All of the queue to see, the last put there first
class WantedScreen extends StatelessWidget {
  const WantedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.diary_want.tr())),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'diary_want',
        onPressed: () => showWantSheet(context),
        icon: const Icon(Icons.bookmark_add_outlined),
        label: Text(LocaleKeys.diary_want_add.tr()),
      ),
      body: ValueListenableBuilder<DiaryFile>(
        valueListenable: Diary.current,
        builder: (context, diary, _) {
          final byId = {for (final work in diary.works) work['id']: work};
          final ids = diaryWanted(diary.works, diary.entries);
          if (ids.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(LocaleKeys.diary_want_empty.tr(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge),
              ),
            );
          }
          return LayoutBuilder(
            builder: (context, box) => CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
                diaryWorksSliver(
                  context,
                  [
                    for (final id in ids)
                      DiaryWorkTile(
                        key: ValueKey(id),
                        work: byId[id]!,
                        summary: Diary.summaryOf(id),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => WorkScreen(workId: id)),
                        ),
                      ),
                  ],
                  true,
                  box.maxWidth,
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
          );
        },
      ),
    );
  }
}
