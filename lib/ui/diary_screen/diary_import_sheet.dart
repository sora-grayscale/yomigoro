import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_import.dart';
import 'package:openreads/logic/diary/diary_import_file.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// The works of a file shown before they are added, each with its poster
/// and whether it is new, there already or repeated in the file; the user
/// ticks the ones to add. Gives their places in the file, null when
/// nothing is to be added.
Future<Set<int>?> showDiaryImportSheet(
    BuildContext context, DiaryImportFile file) {
  final diary = Diary.current.value;
  final matches = diaryImportMatches(diary.works, file.rows);
  return Navigator.of(context).push<Set<int>>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _ImportSheet(file: file, matches: matches),
  ));
}

class _ImportSheet extends StatefulWidget {
  const _ImportSheet({required this.file, required this.matches});

  final DiaryImportFile file;
  final List<DiaryImportMatch> matches;

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  late final Set<int> _chosen;

  @override
  void initState() {
    super.initState();
    // a repeat in the file is left out unless asked for
    _chosen = {
      for (var i = 0; i < widget.matches.length; i++)
        if (widget.matches[i].earlier < 0) i,
    };
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.file.rows;
    final all = _chosen.length == rows.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(LocaleKeys.diary_import_check.tr()),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _chosen.clear();
              if (!all) _chosen.addAll(List.generate(rows.length, (i) => i));
            }),
            child: Text(all
                ? LocaleKeys.diary_import_choose_none.tr()
                : LocaleKeys.diary_import_choose_all.tr()),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: rows.length,
        itemBuilder: (context, i) => _WorkTile(
          work: rows[i],
          image: widget.file.coverOf(rows[i]),
          match: widget.matches[i],
          repeated: widget.matches[i].earlier < 0
              ? null
              : rows[widget.matches[i].earlier],
          chosen: _chosen.contains(i),
          onChanged: (on) => setState(() {
            if (on) {
              _chosen.add(i);
            } else {
              _chosen.remove(i);
            }
          }),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FilledButton.icon(
        onPressed: _chosen.isEmpty
            ? null
            : () => Navigator.of(context).pop(Set<int>.of(_chosen)),
        icon: const Icon(Icons.download_done_rounded),
        label: Text(_chosen.isEmpty
            ? LocaleKeys.diary_import_none_chosen.tr()
            : LocaleKeys.diary_import_confirm.tr(args: ['${_chosen.length}'])),
      ),
    );
  }
}

class _WorkTile extends StatelessWidget {
  const _WorkTile({
    required this.work,
    required this.image,
    required this.match,
    required this.repeated,
    required this.chosen,
    required this.onChanged,
  });

  final DiaryRow work;
  final Uint8List? image;
  final DiaryImportMatch match;
  final DiaryRow? repeated;
  final bool chosen;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = '${work['title'] ?? ''}';
    final year = work['year'];
    final known = match.known.isNotEmpty ? Diary.work(match.known) : null;
    const width = 56.0;
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(diaryCoverRadius),
      child: SizedBox(
        width: width,
        height: width * 1.5,
        child: image == null
            ? TitleCover(title: title, foot: '${year ?? ''}')
            : Image.memory(
                image!,
                fit: BoxFit.cover,
                cacheWidth:
                    (width * MediaQuery.devicePixelRatioOf(context)).round(),
                errorBuilder: (_, __, ___) =>
                    TitleCover(title: title, foot: '${year ?? ''}'),
              ),
      ),
    );
    final String state;
    final Color stateColor;
    if (repeated != null) {
      state = LocaleKeys.diary_import_repeat.tr();
      stateColor = scheme.error;
    } else if (known != null) {
      state = LocaleKeys.diary_import_known.tr();
      stateColor = scheme.tertiary;
    } else {
      state = LocaleKeys.diary_import_new.tr();
      stateColor = scheme.primary;
    }
    return CheckboxListTile(
      value: chosen,
      onChanged: (on) => onChanged(on ?? false),
      controlAffinity: ListTileControlAffinity.trailing,
      isThreeLine: true,
      secondary: GestureDetector(
        onTap: image == null ? null : () => _showLarge(context, title),
        child: cover,
      ),
      title: Text(
        [title, if (year != null) '$year'].join('  '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(diaryKindText(diaryKind(work)),
                style: theme.textTheme.bodySmall),
            Text(state,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: stateColor, fontWeight: FontWeight.w600)),
            if (known != null)
              Text('${known['title']}' == title
                  ? LocaleKeys.diary_import_known_how.tr()
                  : '${known['title']}'),
            if (repeated != null && '${repeated!['title']}' != title)
              Text('${repeated!['title']}'),
          ],
        ),
      ),
    );
  }

  void _showLarge(BuildContext context, String title) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(diaryCoverRadius),
              child: Image.memory(image!, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }
}
