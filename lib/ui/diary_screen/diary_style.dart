import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';

/// How the diary looks: the words written are what's seen first, the rest
/// is one quiet line. No posters, no cards.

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

/// The details of an entry in one line: rating, part, place, company
String diaryEntryLine(DiaryRow entry, {bool rating = true}) {
  final value = entry['rating'];
  return [
    if (rating && value is int) diaryRatingText(value),
    for (final key in ['part', 'place', 'with_whom'])
      if (entry[key] is String) entry[key] as String,
  ].join(' · ');
}

/// The year and creators of a work in one line
String diaryWorkLine(DiaryRow work) {
  return [
    if (work['year'] != null) '${work['year']}',
    if (work['creators'] is String) work['creators'] as String,
  ].join(' · ');
}

/// Years between two dates of viewings, for the gap between them on a
/// work: "7年", "約18年" when a day or month isn't known; null under a year
String? diaryGapText(String newer, String older) {
  if (newer.isEmpty || older.isEmpty) return null;
  int part(String date, int start, int end) =>
      date.length >= end ? int.parse(date.substring(start, end)) : 0;
  final exact = newer.length == 10 && older.length == 10;
  final months = (part(newer, 0, 4) - part(older, 0, 4)) * 12 +
      (newer.length >= 7 && older.length >= 7
          ? part(newer, 5, 7) - part(older, 5, 7)
          : 0);
  var years = months ~/ 12;
  if (exact && months % 12 == 0 && part(newer, 8, 10) < part(older, 8, 10)) {
    years--;
  }
  if (years < 1) return null;
  return exact
      ? LocaleKeys.diary_gap.tr(args: ['$years'])
      : LocaleKeys.diary_gap_about.tr(args: ['$years']);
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

  TextStyle? get heading => _theme.textTheme.titleSmall
      ?.copyWith(color: colors.primary, fontWeight: FontWeight.w600);
}
