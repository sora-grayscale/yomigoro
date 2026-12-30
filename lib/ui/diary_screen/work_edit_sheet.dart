import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

/// Opens the sheet to edit the title and other details of a work
Future<void> showWorkEditSheet(BuildContext context, DiaryRow work) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // a swipe down would close it past the question whether to discard
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _WorkEditSheet(work: work),
  );
}

class _WorkEditSheet extends StatefulWidget {
  const _WorkEditSheet({required this.work});

  final DiaryRow work;

  @override
  State<_WorkEditSheet> createState() => _WorkEditSheetState();
}

class _WorkEditSheetState extends State<_WorkEditSheet> {
  late final _fields = {
    for (final key in [
      'title',
      'title_reading',
      'original_title',
      'year',
      'creators',
    ])
      key: TextEditingController(
          text: widget.work[key] == null ? '' : '${widget.work[key]}'),
  };
  late final Map<String, String> _open;
  late String _kind = diaryKind(widget.work);
  late final String _openKind = _kind;
  late bool _hidden = diaryHidden(widget.work);
  late final bool _openHidden = _hidden;
  String? _error;
  bool _saving = false;

  bool get _changed =>
      _kind != _openKind ||
      _hidden != _openHidden ||
      _fields.entries.any((field) => field.value.text != _open[field.key]);

  @override
  void initState() {
    super.initState();
    _open = {
      for (final field in _fields.entries) field.key: field.value.text,
    };
    for (final controller in _fields.values) {
      controller.addListener(_rebuild);
    }
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<bool> _confirmDiscard() async {
    if (!_changed) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(LocaleKeys.discard_changes.tr()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(LocaleKeys.cancel.tr()),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(LocaleKeys.discard.tr()),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final year = diaryYear(_fields['year']!.text);
    if (year == invalidDiaryYear) {
      setState(() => _error = LocaleKeys.diary_invalid_year.tr());
      return;
    }
    // fields this version doesn't know are kept
    final work = <String, Object?>{...widget.work, 'updated': Diary.now()};
    // "series" of v2.13.0-ja.39 becomes the kind it is shown as; a kind of
    // a later version stays unless another is chosen
    if (_kind != _openKind || widget.work['kind'] == diaryOldSeries) {
      work['kind'] = _kind;
    }
    if (_hidden != _openHidden) {
      work.remove('private');
      if (_hidden) work['private'] = true;
    }
    _fields.forEach((key, controller) {
      final text = controller.text.trim();
      if (key == 'year') {
        work.remove(key);
        if (year != null) work[key] = year;
      } else if (text.isEmpty) {
        work.remove(key);
      } else {
        work[key] = text;
      }
    });
    setState(() => _saving = true);
    try {
      await Diary.save(work: work);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = diaryErrorText(error);
        });
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    showDiarySnackBar(LocaleKeys.diary_work_saved.tr(), undo: () async {
      // unless it was changed or deleted since
      if (Diary.work(work['id'] as String)?['updated'] == work['updated']) {
        await Diary.save(work: widget.work);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final labels = {
      'title': LocaleKeys.diary_title.tr(),
      'title_reading': LocaleKeys.diary_title_reading.tr(),
      'original_title': LocaleKeys.diary_original_title.tr(),
      'year': LocaleKeys.diary_year.tr(),
      'creators': LocaleKeys.diary_creators.tr(),
    };
    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        // a save under way closes the sheet itself
        if (didPop || _saving) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        // the fields scroll, 保存 stays above the keyboard
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(children: [
                IconButton(
                  tooltip: LocaleKeys.cancel.tr(),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _saving
                      ? null
                      : () async {
                          if (await _confirmDiscard() && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                ),
                Expanded(
                  child: Text(LocaleKeys.diary_edit_work.tr(),
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DiaryKindChips(
                      chosen: _kind,
                      onChosen: (kind) => setState(() => _kind = kind!),
                    ),
                    const SizedBox(height: 16),
                    for (final entry in _fields.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: entry.value,
                          keyboardType:
                              entry.key == 'year' ? TextInputType.number : null,
                          decoration:
                              diaryField(context, label: labels[entry.key]),
                        ),
                      ),
                    DiaryHiddenSwitch(
                      value: _hidden,
                      onChanged: (hidden) => setState(() => _hidden = hidden),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(LocaleKeys.save.tr()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
