import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

/// Opens the sheet to edit the title and other details of a work
Future<void> showWorkEditSheet(BuildContext context, DiaryRow work) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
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
  String? _error;

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    // fields this version doesn't know are kept
    final work = <String, Object?>{...widget.work, 'updated': Diary.now()};
    _fields.forEach((key, controller) {
      final text = controller.text.trim();
      if (text.isEmpty) {
        work.remove(key);
      } else {
        work[key] = key == 'year' ? int.tryParse(text) ?? text : text;
      }
    });
    try {
      await Diary.save(work: work);
    } on DiaryError catch (error) {
      setState(() => _error = diaryErrorText(error));
      return;
    }
    if (mounted) Navigator.of(context).pop();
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(LocaleKeys.diary_edit_work.tr(),
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            for (final entry in _fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: entry.value,
                  keyboardType:
                      entry.key == 'year' ? TextInputType.number : null,
                  decoration: InputDecoration(
                    labelText: labels[entry.key],
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _save,
                child: Text(LocaleKeys.save.tr()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
