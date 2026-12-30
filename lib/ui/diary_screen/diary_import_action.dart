import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/incoming_cards.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_import_file.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/diary_screen/diary_import_progress.dart';
import 'package:openreads/ui/diary_screen/diary_import_sheet.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart'
    show showDiarySnackBar;
import 'package:saf_util/saf_util.dart';

/// A file of works to add, picked and added; what came of it in a snack
/// bar. See docs/media-diary.md, 取り込み.
Future<void> importDiaryWorks(BuildContext context) async {
  final navigator = Navigator.of(context);
  final List<int>? bytes;
  try {
    final read = await _pickFile();
    if (read == null) return;
    bytes = await withDiaryProgress(
        navigator, LocaleKeys.diary_import_reading.tr(), read);
  } catch (_) {
    showDiarySnackBar(LocaleKeys.diary_import_unreadable.tr());
    return;
  }
  if (bytes == null) return;
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  try {
    final file = await withDiaryProgress(navigator,
        LocaleKeys.diary_import_reading.tr(), () => readDiaryImportFile(data));
    if (file.rows.isEmpty) {
      showDiarySnackBar(LocaleKeys.diary_import_nothing.tr());
      return;
    }
    if (!context.mounted) return;
    // seen and ticked before anything is kept
    final chosen = await showDiaryImportSheet(context, file);
    if (chosen == null) {
      showDiarySnackBar(LocaleKeys.diary_import_cancelled.tr());
      return;
    }
    final added = await withDiaryProgress(navigator,
        LocaleKeys.diary_import_adding.tr(), () => file.apply(chosen));
    if (added.added == 0 && added.known == 0) {
      showDiarySnackBar(LocaleKeys.diary_import_nothing.tr());
    } else if (added.known == 0) {
      showDiarySnackBar(
          LocaleKeys.diary_import_added.tr(args: ['${added.added}']),
          undo: added.undo);
    } else {
      showDiarySnackBar(
          LocaleKeys.diary_import_added_known
              .tr(args: ['${added.added}', '${added.known}']),
          undo: added.undo);
    }
  } on DiaryError catch (error) {
    final place = error.id;
    showDiarySnackBar(place is int
        ? LocaleKeys.diary_import_invalid_work
            .tr(args: ['${place + 1}', error.code])
        : LocaleKeys.diary_import_invalid.tr(args: [error.code]));
  } catch (error) {
    showDiarySnackBar(
        LocaleKeys.diary_save_failed.tr(args: ['${error.runtimeType}']));
  }
}

/// The way to read the file picked, null when none was
Future<Future<List<int>?> Function()?> _pickFile() async {
  if (Platform.isAndroid) {
    final picked = await SafUtil().pickFile();
    if (picked == null) return null;
    // read whole, as one read may stop short with files in the cloud
    return () => IncomingCards.readUri(picked.uri);
  }
  final picked = await FilePicker.pickFile();
  if (picked == null) return null;
  return picked.readAsBytes;
}
