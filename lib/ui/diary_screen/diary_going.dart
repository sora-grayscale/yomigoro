import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_next.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

// the works something is being logged of
final _recording = <Object?>{};

/// Logs [part] of a series as seen today, at once: the feeling can be
/// written from the message, or it is undone there
Future<void> recordNextPart(
    BuildContext context, DiaryRow work, String part) async {
  // a press that came twice isn't two episodes
  if (!_recording.add(work['id'])) return;
  final again = Future<void>.delayed(const Duration(milliseconds: 600));
  final navigator = Navigator.of(context);
  final now = Diary.now();
  final id = Diary.newId();
  DiaryLanding.expect(id);
  try {
    await Diary.save(entry: {
      'id': id,
      'work_id': work['id'],
      'type': diaryViewing,
      'date': Diary.today(),
      'part': part,
      'created': now,
      'updated': now,
    });
  } catch (error) {
    showDiarySnackBar(diaryErrorText(error));
    return;
  } finally {
    // not before it is saved, and the next is offered
    again.then((_) => _recording.remove(work['id']));
  }
  HapticFeedback.lightImpact();
  showDiarySnackBar(
    LocaleKeys.diary_next_saved.tr(args: [work['title'] as String, part]),
    undo: () => Diary.deleteEntry(id),
    more: LocaleKeys.diary_next_feeling.tr(),
    onMore: () {
      for (final entry in Diary.current.value.entries) {
        if (entry['id'] == id && navigator.mounted) {
          showEntrySheet(navigator.context, entry: entry);
          return;
        }
      }
    },
  );
}

/// The series being watched (続きから) above the entries: a cover, and one
/// press to log the next episode
class DiaryGoingRow extends StatefulWidget {
  const DiaryGoingRow({super.key, required this.diary, required this.onOpen});

  final DiaryFile diary;
  final void Function(Object? id, String from) onOpen;

  @override
  State<DiaryGoingRow> createState() => _DiaryGoingRowState();
}

class _DiaryGoingRowState extends State<DiaryGoingRow> {
  // as first shown: the one pressed stays under the finger, though it is
  // the last seen then
  List<String> _order = const [];

  @override
  Widget build(BuildContext context) {
    final going = {
      for (final one in diaryContinuing(
          widget.diary.works, widget.diary.entries, Diary.today()))
        one.id: one,
    };
    _order = [
      for (final id in going.keys)
        if (!_order.contains(id)) id,
      for (final id in _order)
        if (going.containsKey(id)) id,
    ];
    if (_order.isEmpty) return const SizedBox.shrink();
    final byId = {for (final work in widget.diary.works) work['id']: work};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Semantics(
            header: true,
            child: Text(LocaleKeys.diary_going.tr(),
                style: DiaryText(context).title),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final id in _order) ...[
                if (id != _order.first) const SizedBox(width: 16),
                _Going(
                  key: ValueKey(id),
                  work: byId[id]!,
                  part: going[id]!.part,
                  onOpen: () => widget.onOpen(id, 'going $id'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Going extends StatelessWidget {
  const _Going({
    super.key,
    required this.work,
    required this.part,
    required this.onOpen,
  });

  final DiaryRow work;
  final String part;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final title = work['title'] as String;
    final said = LocaleKeys.diary_next_watched.tr(args: [part]);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    final style = DiaryText(context);
    // narrow, for the buttons of two to be seen at once
    return SizedBox(
      width: 148 * scale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: '$title、${LocaleKeys.diary_open_work.tr()}',
            excludeSemantics: true,
            onTap: onOpen,
            child: InkWell(
              borderRadius: BorderRadius.circular(diaryCoverRadius),
              onTap: onOpen,
              child: Row(
                children: [
                  DiaryCoverHero(
                    tag: 'going ${work['id']}',
                    child: DiaryCoverImage(work: work, width: 40),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: style.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: '$title、$said',
            excludeSemantics: true,
            onTap: () => recordNextPart(context, work, part),
            child: FilledButton.tonal(
              onPressed: () => recordNextPart(context, work, part),
              style: FilledButton.styleFrom(
                foregroundColor: style.colors.onSurface,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 44),
              ),
              // told whole, on more lines if long
              child: Text(said, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}
