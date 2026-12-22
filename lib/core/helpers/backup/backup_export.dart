import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:archive/archive.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:openreads/database/database_provider.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_store.dart';
import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/main.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:share_plus/share_plus.dart';

class BackupExport {
  static Future<void> createLocalBackupLegacyStorage(
      BuildContext context) async {
    final tmpBackupPath = await prepareTemporaryBackup(context);
    if (tmpBackupPath == null) return;

    try {
      if (!context.mounted) return;
      final backupPath = await BackupGeneral.openFolderPicker(context);
      if (backupPath == null) return;
      final fileName = await _prepareBackupFileName();

      final filePath = '$backupPath/$fileName';

      await File(tmpBackupPath).copy(filePath);

      BackupGeneral.showInfoSnackbar(LocaleKeys.backup_successfull.tr());
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
    }
  }

  static Future<void> createLocalBackup(BuildContext context) async {
    final tmpBackupPath = await prepareTemporaryBackup(context);
    if (tmpBackupPath == null || !context.mounted) return;
    final selectedDirectory =
        await SafUtil().pickDirectory(writePermission: true);
    if (selectedDirectory == null) return;
    await SafStream().writeFileBytes(
      selectedDirectory.uri,
      await _prepareBackupFileName(),
      'application/zip',
      await File(tmpBackupPath).readAsBytes(),
    );
    BackupGeneral.showInfoSnackbar(LocaleKeys.backup_successfull.tr());
  }

  /// Hand the temporary file to the OS. Selecting a destination does not
  /// guarantee that a cloud provider has finished uploading the backup.
  static Future<void> shareBackup(
    BuildContext context, {
    Future<String?> Function(BuildContext) prepare = prepareTemporaryBackup,
    Future<ShareResult> Function(ShareParams)? share,
  }) async {
    final file = await prepare(context);
    if (file == null || !context.mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize && !box.size.isEmpty
        ? box.localToGlobal(Offset.zero) & box.size
        : Rect.fromCenter(
            center: MediaQuery.sizeOf(context).center(Offset.zero),
            width: 1,
            height: 1);
    await (share ?? SharePlus.instance.share)(ShareParams(
      files: [XFile(file)],
      sharePositionOrigin: origin,
    ));
  }

  static Future<String?> prepareTemporaryBackup(BuildContext context) async {
    try {
      // the deleted books too, they can be restored after a restore
      final books = await bookCubit.getAllBooksIncludingDeleted();
      // a diary without books is backed up too
      final diary = await DiaryStore(DatabaseProvider.dbProvider.db).read();
      if (books.isEmpty && diary.works.isEmpty) {
        BackupGeneral.showInfoSnackbar(LocaleKeys.backup_empty_shelf.tr());
        return null;
      }
      final listOfBookJSONs = List<String>.empty(growable: true);
      final coverFiles = List<File>.empty(growable: true);

      for (var book in books) {
        // Making sure no covers are stored as JSON
        final bookWithCoverNull = book.copyWithNullCover();

        // a cover file that's missing isn't in the backup: the book is
        // saved without it, so that it's restored and not skipped
        final coverFile = File('${appDocumentsDirectory.path}/${book.id}.jpg');
        if (book.hasCover &&
            await coverFile.exists() &&
            await coverFile.length() > 0) {
          coverFiles.add(coverFile);
        } else {
          bookWithCoverNull.hasCover = false;
        }

        listOfBookJSONs.add(encodeBookRecord(bookWithCoverNull.toJSON()));
      }

      // ignore: use_build_context_synchronously
      final challengeTargets = await _getChallengeTargets(context);

      // ignore: use_build_context_synchronously
      return await _writeTempBackupFile(
        listOfBookJSONs,
        challengeTargets,
        coverFiles,
        diary,
        await DiaryCovers.ownFiles(),
      );
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());

      return null;
    }
  }

  static Future<String?> _getChallengeTargets(BuildContext context) async {
    if (!context.mounted) return null;

    final state = BlocProvider.of<ChallengeBloc>(context).state;

    if (state is SetChallengeState) {
      return state.yearlyChallenges;
    }

    return null;
  }

  // Current backup version: 5
  static Future<String?> _writeTempBackupFile(
    List<String> listOfBookJSONs,
    String? challengeTargets,
    List<File>? coverFiles,
    DiaryFile diary, [
    Map<String, File> ownCovers = const {},
  ]) async {
    final fileName = await _prepareBackupFileName();
    final tmpFilePath = '${appTempDirectory.path}/$fileName';

    try {
      final covers = <String, Uint8List>{};
      for (final coverFile in coverFiles ?? const <File>[]) {
        covers[coverFile.path.split('/').last] = await coverFile.readAsBytes();
      }
      // the user's own covers of the diary, of works that are there
      final workIds = {for (final work in diary.works) work['id']};
      final diaryCovers = <String, Uint8List>{};
      for (final entry in ownCovers.entries) {
        if (!workIds.contains(entry.key)) continue;
        try {
          diaryCovers[entry.key] = await entry.value.readAsBytes();
        } on FileSystemException {
          // gone meanwhile: the work is backed up without it
        }
      }

      // compressing hundreds of covers takes a while, not on the UI thread
      final encodedArchive = await compute(
        _encodeBackup,
        _BackupContents(
          books: listOfBookJSONs.join('@@@@@'),
          challengeTargets: challengeTargets,
          readingLog: jsonEncode([
            for (final entry in await bookCubit.repository.getReadingLog())
              entry.toJSON(),
          ]),
          memos: jsonEncode([
            for (final memo in await bookCubit.repository.getMemos())
              memo.toJSON(),
          ]),
          diary: diary.toText(),
          covers: covers,
          diaryCovers: diaryCovers,
          info: await _prepareBackupInfo(),
        ),
      );

      await File(tmpFilePath).writeAsBytes(encodedArchive, flush: true);

      return tmpFilePath;
    } on FormatException {
      BackupGeneral.showInfoSnackbar(LocaleKeys.backup_invalid_data.tr());
      return null;
    } on DiaryError {
      BackupGeneral.showInfoSnackbar(LocaleKeys.backup_invalid_data.tr());
      return null;
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());

      return null;
    }
  }

  static Future<String> _getAppVersion() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();

    return packageInfo.version;
  }

  static Future<String> _prepareBackupFileName() async {
    final date = DateTime.now();
    final backupDate =
        '${date.year}_${date.month}_${date.day}-${date.hour}_${date.minute}_${date.second}';

    return 'Openreads-$backupDate.backup';
  }

  static Future<String> _prepareBackupInfo() async {
    final appVersion = await _getAppVersion();

    return 'App version: $appVersion\nBackup version: 5';
  }
}

class _BackupContents {
  const _BackupContents({
    required this.books,
    required this.challengeTargets,
    required this.readingLog,
    required this.memos,
    required this.diary,
    required this.covers,
    required this.diaryCovers,
    required this.info,
  });

  final String books;
  final String? challengeTargets;
  final String readingLog;
  final String memos;
  final String diary;
  final Map<String, Uint8List> covers;
  final Map<String, Uint8List> diaryCovers;
  final String info;
}

// a backup of version 5: books.backup, challenges.backup,
// reading_log.backup, book_memos.backup, diary.backup, <id>.jpg covers,
// diary_covers/<work id>.jpg own covers of the diary and info.txt in a zip
List<int> _encodeBackup(_BackupContents contents) {
  final plan = RestorePlan.parse(
    records: contents.books,
    readingLog: contents.readingLog,
    bookMemos: contents.memos,
    diary: contents.diary,
    readCover: (id) => contents.covers['$id.jpg'],
  );
  if (plan.missingCovers != 0) throw const FormatException('Incomplete covers');
  final archive = Archive();

  void add(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));

  add('books.backup', utf8.encode(contents.books));
  final challengeTargets = contents.challengeTargets;
  if (challengeTargets != null) {
    add('challenges.backup', utf8.encode(challengeTargets));
  }
  // the pages read each day, of よみごろ; other apps leave it out
  add('reading_log.backup', utf8.encode(contents.readingLog));
  // the notes on books (読書メモ), of よみごろ too
  add('book_memos.backup', utf8.encode(contents.memos));
  // the viewing diary (鑑賞記録), with a version of its own
  add(diaryFileName, utf8.encode(contents.diary));
  contents.covers.forEach(add);
  contents.diaryCovers
      .forEach((id, bytes) => add('$diaryCoversFolder/$id.jpg', bytes));
  add('info.txt', utf8.encode(contents.info));

  return ZipEncoder().encode(archive);
}
