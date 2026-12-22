import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';

/// How the diary looks: covers to find works by, the words written to read,
/// and the rest in one quiet line. No cards.

/// The text of a chip, in full colour when it is chosen; the theme's is
/// too faint there
TextStyle? diaryChipText(BuildContext context, bool chosen) =>
    chosen ? TextStyle(color: Theme.of(context).colorScheme.onSurface) : null;

/// A field to write in: a quiet box, with a line under it while written in
InputDecoration diaryField(BuildContext context, {String? label}) {
  final colors = Theme.of(context).colorScheme;
  // an underline keeps the label inside the box
  InputBorder border(BorderSide side) => UnderlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: side,
      );
  return InputDecoration(
    labelText: label,
    filled: true,
    fillColor: colors.surfaceContainerHigh,
    border: border(BorderSide.none),
    enabledBorder: border(BorderSide.none),
    focusedBorder: border(BorderSide(color: colors.primary, width: 1.5)),
  );
}

/// A rating as one star and a number: ★4.5, ★4
String diaryRatingText(int rating) {
  final stars =
      rating % 10 == 0 ? '${rating ~/ 10}' : (rating / 10).toStringAsFixed(1);
  return '★$stars';
}

/// A date the day isn't known of: 2026年12月ごろ, 2026年ごろ; null for a
/// day or no date
String? diaryAboutText(BuildContext context, String? date) {
  if (date == null || (date.length != 7 && date.length != 4)) return null;
  return LocaleKeys.diary_about.tr(args: [diaryDateText(context, date)]);
}

/// The details of an entry in one line: part, place, company
String diaryEntryLine(DiaryRow entry) {
  return [
    for (final key in ['part', 'place', 'with_whom'])
      if (entry[key] is String) entry[key] as String,
  ].join(' · ');
}

/// One quiet line under an entry: [before], the rating in the accent
/// color, then the details; nothing when there's nothing to say
Widget diaryMetaLine(BuildContext context, DiaryRow entry,
    {List<String> before = const []}) {
  final style = DiaryText(context);
  final rating = entry['rating'];
  final details = diaryEntryLine(entry);
  final parts = <InlineSpan>[];
  void add(InlineSpan span) {
    if (parts.isNotEmpty) parts.add(TextSpan(text: ' · ', style: style.meta));
    parts.add(span);
  }

  for (final text in before) {
    add(TextSpan(text: text, style: style.meta));
  }
  if (rating is int) {
    add(TextSpan(text: diaryRatingText(rating), style: style.accent));
  }
  if (details.isNotEmpty) add(TextSpan(text: details, style: style.meta));
  if (parts.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text.rich(TextSpan(children: parts)),
  );
}

/// The year and creators of a work in one line, its kind first when
/// [kind]: アニメ · 2023 · 監督
String diaryWorkLine(DiaryRow work, {bool kind = false}) {
  return [
    if (kind) diaryKindText(diaryKind(work)),
    if (work['year'] != null) '${work['year']}',
    if (work['creators'] is String) work['creators'] as String,
  ].join(' · ');
}

/// 映画, ドラマ, アニメ or そのほか
String diaryKindText(String kind) => 'diary_kind_$kind'.tr();

/// The kinds of [works], in the order of [diaryKinds]
List<String> diaryKindsOf(Iterable<DiaryRow> works) {
  final found = {for (final work in works) diaryKind(work)};
  return [
    for (final kind in diaryKinds)
      if (found.contains(kind)) kind,
  ];
}

/// One row of chips to choose a kind of: [kinds], and すべて first when
/// [all], which is null chosen
class DiaryKindChips extends StatelessWidget {
  const DiaryKindChips({
    super.key,
    required this.chosen,
    required this.onChosen,
    this.kinds = diaryKinds,
    this.all = false,
  });

  final String? chosen;
  final ValueChanged<String?> onChosen;
  final List<String> kinds;
  final bool all;

  @override
  Widget build(BuildContext context) {
    Widget chip(String? kind, String label) => ChoiceChip(
          label: Text(label),
          labelStyle: diaryChipText(context, chosen == kind),
          visualDensity: VisualDensity.compact,
          selected: chosen == kind,
          onSelected: (_) => onChosen(kind),
        );
    // a few chips, on two lines rather than cut off when narrow
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (all) chip(null, LocaleKeys.diary_kind_all.tr()),
        for (final kind in kinds) chip(kind, diaryKindText(kind)),
      ],
    );
  }
}

/// Years between two dates of viewings, for the gap between them on a
/// work: "7年" between days, "約18年" when a day or month isn't known;
/// null when it may be under a year
String? diaryGapText(String newer, String older) {
  if (newer.isEmpty || older.isEmpty) return null;
  final List<int> a = _bounds(older);
  final List<int> b = _bounds(newer);
  // the gap is at least from the end of the older date to the start of
  // the newer one, at most from its start to the end of the newer one
  final least = _months(a[3], a[4], a[5], b[0], b[1], b[2]);
  if (least < 12) return null;
  if (newer.length == 10 && older.length == 10) {
    final years = least ~/ 12;
    return years == 1
        ? LocaleKeys.diary_gap_one.tr()
        : LocaleKeys.diary_gap.tr(args: ['$years']);
  }
  final most = _months(a[0], a[1], a[2], b[3], b[4], b[5]);
  final years = ((least + most) / 24).round();
  return years == 1
      ? LocaleKeys.diary_gap_about_one.tr()
      : LocaleKeys.diary_gap_about.tr(args: ['$years']);
}

/// The first and last day a date may be: year, month, day of each
List<int> _bounds(String date) {
  final year = int.parse(date.substring(0, 4));
  final month = date.length >= 7 ? int.parse(date.substring(5, 7)) : null;
  final day = date.length == 10 ? int.parse(date.substring(8, 10)) : null;
  final lastMonth = month ?? 12;
  final lastDay = day ?? DateTime(year, lastMonth + 1, 0).day;
  return [year, month ?? 1, day ?? 1, year, lastMonth, lastDay];
}

/// Whole months from one day to a later one
int _months(int y1, int m1, int d1, int y2, int m2, int d2) {
  return (y2 - y1) * 12 + (m2 - m1) - (d2 < d1 ? 1 : 0);
}

/// Text styles of the diary, from the theme
class DiaryText {
  DiaryText(BuildContext context)
      : _theme = Theme.of(context),
        colors = Theme.of(context).colorScheme;

  final ThemeData _theme;
  final ColorScheme colors;

  TextStyle? get title => _theme.textTheme.titleMedium
      ?.copyWith(fontWeight: FontWeight.w600, height: 1.3);

  TextStyle? get feeling => _theme.textTheme.bodyLarge
      ?.copyWith(color: colors.onSurface, height: 1.55);

  TextStyle? get meta =>
      _theme.textTheme.labelMedium?.copyWith(color: colors.onSurfaceVariant);

  TextStyle? get accent =>
      _theme.textTheme.labelMedium?.copyWith(color: colors.primary);

  /// Under a cover
  TextStyle? get caption => _theme.textTheme.labelMedium
      ?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w600);

  TextStyle? get heading => _theme.textTheme.titleLarge
      ?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w700);
}

/// Keeps a work from friends (友達に見せない)
class DiaryHiddenSwitch extends StatelessWidget {
  const DiaryHiddenSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(LocaleKeys.diary_hidden.tr()),
        subtitle: Text(LocaleKeys.diary_hidden_note.tr()),
        value: value,
        onChanged: onChanged,
      );
}
