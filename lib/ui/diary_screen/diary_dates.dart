import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';

/// A date of the diary as text: 2026年12月21日, 2026年12月, 2026年 or
/// 日付なし, in the language of the app
String diaryDateText(BuildContext context, String? date) {
  final locale = Localizations.localeOf(context).toString();
  final parsed = _parse(date);
  if (parsed == null) return LocaleKeys.diary_undated.tr();
  switch (date!.length) {
    case 4:
      return LocaleKeys.diary_year_heading.tr(args: [date]);
    case 7:
      return DateFormat.yMMMM(locale).format(parsed);
    default:
      return DateFormat.yMMMd(locale).format(parsed);
  }
}

/// The heading a date is under in the timeline: its month, its year or
/// none
String diaryDateHeading(BuildContext context, String? date) {
  if (date == null || date.isEmpty) return LocaleKeys.diary_undated.tr();
  return diaryDateText(context, date.length >= 7 ? date.substring(0, 7) : date);
}

DateTime? _parse(String? date) {
  if (date == null || date.isEmpty) return null;
  final parts = date.split('-').map(int.parse).toList();
  return DateTime(parts[0], parts.length > 1 ? parts[1] : 1,
      parts.length > 2 ? parts[2] : 1);
}

String _two(int n) => n.toString().padLeft(2, '0');

String _dayOf(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${_two(day.month)}-${_two(day.day)}';

/// Lets the date of an entry be chosen: a day, a month, a year or none.
/// Returns '' for none, null if nothing was chosen.
Future<String?> chooseDiaryDate(BuildContext context, String current) {
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) {
      final now = DateTime.now();
      Widget option(
          IconData icon, String label, Future<String?> Function() pick) {
        return ListTile(
          leading: Icon(icon),
          title: Text(label),
          onTap: () async {
            final date = await pick();
            if (date != null && sheetContext.mounted) {
              Navigator.of(sheetContext).pop(date);
            }
          },
        );
      }

      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(Icons.today_rounded, LocaleKeys.diary_today.tr(),
                () async => Diary.today()),
            option(Icons.history_rounded, LocaleKeys.diary_yesterday.tr(),
                () async => _dayOf(now.subtract(const Duration(days: 1)))),
            option(Icons.calendar_month_rounded, LocaleKeys.diary_pick_day.tr(),
                () async {
              final day = await showDatePicker(
                context: sheetContext,
                initialDate: _parse(current) ?? now,
                firstDate: DateTime(1900),
                lastDate: now,
              );
              return day == null ? null : _dayOf(day);
            }),
            option(Icons.date_range_rounded, LocaleKeys.diary_month_only.tr(),
                () => _pickMonth(sheetContext, current)),
            option(Icons.event_note_rounded, LocaleKeys.diary_year_only.tr(),
                () => _pickYear(sheetContext, current)),
            option(Icons.help_outline_rounded, LocaleKeys.diary_no_date.tr(),
                () async => ''),
          ],
        ),
      );
    },
  );
}

Future<String?> _pickYear(BuildContext context, String current) {
  final now = DateTime.now();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(LocaleKeys.diary_year_only.tr()),
      content: SizedBox(
        width: 300,
        height: 300,
        child: YearPicker(
          firstDate: DateTime(1900),
          lastDate: now,
          selectedDate: _parse(current) ?? now,
          onChanged: (day) =>
              Navigator.of(dialogContext).pop(day.year.toString()),
        ),
      ),
    ),
  );
}

Future<String?> _pickMonth(BuildContext context, String current) async {
  final year = await _pickYear(context, current);
  if (year == null || !context.mounted) return null;
  final now = DateTime.now();
  final locale = Localizations.localeOf(context).toString();
  final last = int.parse(year) == now.year ? now.month : 12;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(LocaleKeys.diary_year_heading.tr(args: [year])),
      content: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var month = 1; month <= last; month++)
            ActionChip(
              label: Text(DateFormat.MMM(locale).format(DateTime(2000, month))),
              onPressed: () =>
                  Navigator.of(dialogContext).pop('$year-${_two(month)}'),
            ),
        ],
      ),
    ),
  );
}
