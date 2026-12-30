import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:archive/archive_io.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/ui/home_screen/home_screen.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:openreads/core/helpers/helpers.dart';

import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:openreads/core/helpers/backup/restore_progress.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/main.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book_memo.dart';
import 'package:openreads/model/reading_log_entry.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_from_backup_v3.dart';
import 'package:openreads/model/year_from_backup_v3.dart';
import 'package:openreads/model/yearly_challenge.dart';

class BackupImport {
  // how many books the last restore brought back, told when it's done
  static String? _restoreMessage;

  static String _takeRestoreMessage() {
    final message = _restoreMessage ?? LocaleKeys.restore_successfull.tr();
    _restoreMessage = null;
    return message;
  }

  /// The library replaced by the books read from a backup, only once all
  /// of them are read: a backup that can't be read leaves it as it was
  static Future<void> _replaceLibrary(
    List<Book> books,
    List<Uint8List?> covers,
    int skipped, {
    List<ReadingLogEntry> log = const [],
    List<BookMemo> memos = const [],
    DiaryFile? diary,
    Map<String, Uint8List> diaryCovers = const {},
  }) async {
    if (books.isEmpty && (diary?.works.isEmpty ?? true)) {
      throw Exception(LocaleKeys.backup_not_valid.tr());
    }

    // the log of the books there are
    final ids = books.map((e) => e.id).whereType<int>().toSet();
    // written before anything is replaced, like the covers of the books
    final own = diary == null ? null : await DiaryCovers.stageOwn(diaryCovers);
    try {
      await bookCubit.replaceAllBooks(
        books,
        covers,
        log: log.where((e) => ids.contains(e.bookId)).toList(),
        memos: memos.where((e) => ids.contains(e.bookId)).toList(),
        diary: diary,
      );
      // the covers of the diary restored, of the works it has
      await own?.call();
    } finally {
      // read again even if a cover couldn't be saved after the books were
      await ReadingLog.load();
      await BookMemos.load();
      await Diary.load();
    }

    _restoreMessage = skipped == 0
        ? LocaleKeys.restored_books.tr(args: ['${books.length}'])
        : LocaleKeys.restored_books_skipped
            .tr(args: ['${books.length}', '$skipped']);
  }

  static bool _restoring = false;
  static bool get restoring => _restoring;

  /// How many were begun, to know of one meanwhile
  static int restores = 0;

  /// One at a time: they would take each other's files
  static Future<bool> _alone(Future<bool> Function() restore) async {
    if (_restoring) return false;
    _restoring = true;
    restores++;
    try {
      return await restore();
    } finally {
      _restoring = false;
    }
  }

  /// Whether the library was replaced
  static Future<bool> restoreLocalBackupLegacyStorage(BuildContext context) =>
      _alone(() => _restoreLegacyStorage(context));

  /// Whether the library was replaced
  static Future<bool> restoreLocalBackup(BuildContext context) =>
      _alone(() => _restore(context));

  static Future<bool> _restoreLegacyStorage(BuildContext context) async {
    final tmpDir = _freshTmpDir();

    try {
      final archivePath = await BackupGeneral.openFilePicker(context);
      if (archivePath == null || !context.mounted) return false;

      if (archivePath.contains('Openreads-4-')) {
        await whileRestoring(
          context,
          (tell) => _restoreBackupVersion4(context, tell,
              archivePath: archivePath, tmpPath: tmpDir),
        );
      } else if (archivePath.contains('openreads_3_')) {
        await whileRestoring(
          context,
          (tell) => _restoreBackupVersion3(context, tell,
              archivePath: archivePath, tmpPath: tmpDir),
        );
      } else {
        // Because file name is not always possible to read
        // backups v5 is recognized by the info.txt file
        final infoFileVersion =
            _checkInfoFileVersion(File(archivePath).readAsBytesSync(), tmpDir);
        if (infoFileVersion == 5) {
          if (!await _restoreBackupVersion5(
              context, File(archivePath).readAsBytesSync(), tmpDir)) {
            return false;
          }
        } else {
          BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
          return false;
        }
      }

      BackupGeneral.showInfoSnackbar(_takeRestoreMessage());

      if (context.mounted) _showHome(context);
      return true;
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
      return false;
    }
  }

  static void _showHome(BuildContext context) =>
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (_) => false,
      );

  static Future<bool> _restore(BuildContext context) async {
    final tmpDir = _freshTmpDir();

    try {
      if (Platform.isAndroid) {
        final safStream = SafStream();
        final safUtil = SafUtil();

        final pickedFile = await safUtil.pickFile();

        if (pickedFile == null) return false;

        final file = await safStream.readFileBytes(pickedFile.uri);
        if (!context.mounted) return false;

        // Backups v3 and v4 are recognized by their file name
        if (pickedFile.name.contains('Openreads-4-')) {
          await whileRestoring(
            context,
            (tell) => _restoreBackupVersion4(context, tell,
                archiveFile: file, tmpPath: tmpDir),
          );
        } else if (pickedFile.name.contains('openreads_3_')) {
          await whileRestoring(
            context,
            (tell) => _restoreBackupVersion3(context, tell,
                archiveFile: file, tmpPath: tmpDir),
          );
        } else {
          // Because file name is not always possible to read
          // backups v5 is recognized by the info.txt file
          final infoFileVersion = _checkInfoFileVersion(file, tmpDir);
          if (infoFileVersion == 5) {
            if (!await _restoreBackupVersion5(context, file, tmpDir)) {
              return false;
            }
          } else {
            BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
            return false;
          }
        }
      } else {
        final pickedFile = await FilePicker.pickFile();

        if (pickedFile == null) return false;

        final file = await pickedFile.readAsBytes();
        if (!context.mounted) return false;

        // app was ported to other platforms after backup 5 was introduced
        final infoFileVersion = _checkInfoFileVersion(file, tmpDir);
        if (infoFileVersion == null) {
          BackupGeneral.showInfoSnackbar(LocaleKeys.internal_error.tr());
          return false;
        }
        if (infoFileVersion == 5) {
          if (!await _restoreBackupVersion5(context, file, tmpDir)) {
            return false;
          }
        } else {
          BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
          return false;
        }
      }

      BackupGeneral.showInfoSnackbar(_takeRestoreMessage());

      if (context.mounted) _showHome(context);
      return true;
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
      return false;
    }
  }

  static Future<bool> _restoreBackupVersion5(
    BuildContext context,
    Uint8List archiveBytes,
    Directory tmpPath,
  ) async {
    final RestorePlan plan;
    try {
      plan = await whileRestoring(context,
          (_) => compute(_readVersion5, MapEntry(archiveBytes, tmpPath)));
    } catch (_) {
      BackupGeneral.showInfoSnackbar(LocaleKeys.restore_invalid_data.tr());
      return false;
    }
    if (!context.mounted || !await plan.confirm(context) || !context.mounted) {
      return false;
    }
    final challenges = _readChallenges(tmpPath);
    final challengeBloc = BlocProvider.of<ChallengeBloc>(context);
    await whileRestoring(context, (_) async {
      await _replaceLibrary(plan.books, plan.covers, 0,
          log: plan.log,
          memos: plan.memos,
          diary: plan.diary,
          diaryCovers: plan.diaryCovers);
      _replaceChallenges(challengeBloc, challenges);
    });
    return true;
  }

  // both of another isolate, for the screen not to stand still: only files
  // are written, to the folder of this restore
  static void _extract(MapEntry<Uint8List, Directory> backup) {
    final archive = ZipDecoder().decodeBytes(backup.key, throwOnError: true);
    extractArchiveToDiskSync(archive, backup.value.path, throwOnError: true);
  }

  static RestorePlan _readVersion5(MapEntry<Uint8List, Directory> backup) {
    _extract(backup);
    return RestorePlan.read(backup.value);
  }

  static Future<void> _restoreBackupVersion4(
    BuildContext context,
    ValueChanged<String> tell, {
    String? archivePath,
    Uint8List? archiveFile,
    required Directory tmpPath,
  }) async {
    late Uint8List archiveBytes;

    if (archivePath != null) {
      archiveBytes = File(archivePath).readAsBytesSync();
    } else if (archiveFile != null) {
      archiveBytes = archiveFile;
    } else {
      return;
    }

    await compute(_extract, MapEntry(archiveBytes, tmpPath));

    final books = splitBookRecords(
        await File('${tmpPath.path}/books.backup').readAsString());
    if (!context.mounted) return;
    final challenges = _readChallenges(tmpPath);
    final challengeBloc = BlocProvider.of<ChallengeBloc>(context);

    final booksCount = books.length;
    int restoredBooks = 0;

    tell('$restoredBooks/$booksCount');

    // every book is read before the library is replaced
    final newBooks = <Book>[];
    final covers = <Uint8List?>[];
    var skipped = 0;
    for (var book in books) {
      if (book.trim().isEmpty) continue;
      try {
        final newBook = Book.fromJSON(jsonDecode(book));

        Uint8List? cover;
        if (newBook.cover != null) {
          cover = newBook.cover;
          newBook.hasCover = true;
          newBook.cover = null;
        }

        newBooks.add(newBook);
        covers.add(cover);
        restoredBooks++;

        tell('$restoredBooks/$booksCount');
      } catch (e) {
        skipped++;
      }
    }

    await _replaceLibrary(newBooks, covers, skipped);
    _replaceChallenges(challengeBloc, challenges);
  }

  static Future<void> _restoreBackupVersion3(
    BuildContext context,
    ValueChanged<String> tell, {
    String? archivePath,
    Uint8List? archiveFile,
    required Directory tmpPath,
  }) async {
    final Uint8List archiveBytes;
    if (archivePath != null) {
      archiveBytes = File(archivePath).readAsBytesSync();
    } else if (archiveFile != null) {
      archiveBytes = archiveFile;
    } else {
      return;
    }

    await compute(_extract, MapEntry(archiveBytes, tmpPath));

    if (!context.mounted) return;
    final challengeBloc = BlocProvider.of<ChallengeBloc>(context);
    final challenges = await readChallengesVersion3(tmpPath);
    final covers = <Uint8List?>[];
    final books = await readVersion3(
      tmpPath,
      covers,
      onBook: (count, all) => tell('$count/$all'),
    );

    await _replaceLibrary(books, covers, 0);
    // a backup without its years keeps the goals there are
    if (challenges != null) _replaceChallenges(challengeBloc, challenges);
  }

  /// Every book of an extracted backup of version 3, its cover put in
  /// [covers]: all are read before the library is replaced
  @visibleForTesting
  static Future<List<Book>> readVersion3(
    Directory directory,
    List<Uint8List?> covers, {
    void Function(int count, int all)? onBook,
  }) async {
    final db = await openDatabase(path.join(directory.path, 'books.sql'));
    final List<BookFromBackupV3> oldBooks;
    try {
      oldBooks = [
        for (final item in await db.query("Book"))
          BookFromBackupV3.fromJson(item),
      ];
    } finally {
      await db.close();
    }

    final books = <Book>[];
    for (final oldBook in oldBooks) {
      final book = Book.fromBookFromBackupV3(
          oldBook, await createBlurHash(oldBook.bookCoverImg));
      covers.add(book.cover);
      if (book.cover != null) {
        book.hasCover = true;
        book.cover = null;
      }
      books.add(book);
      onBook?.call(books.length, oldBooks.length);
    }
    return books;
  }

  /// The yearly goals of an extracted backup of version 3, empty without
  /// any and null when they aren't in it
  @visibleForTesting
  static Future<String?> readChallengesVersion3(Directory directory) async {
    final file = File(path.join(directory.path, 'years.sql'));
    if (!file.existsSync()) return null;

    final db = await openDatabase(file.path);
    try {
      final challenges = <String>[];
      for (final item in await db.query("Year")) {
        final old = YearFromBackupV3.fromJson(item);
        final year = int.tryParse(old.year ?? '');
        if (year == null) continue;
        challenges.add(json.encode(YearlyChallenge(
          year: year,
          books: old.yearChallengeBooks,
          pages: old.yearChallengePages,
        ).toJSON()));
      }
      return challenges.join('|||||');
    } finally {
      await db.close();
    }
  }

  static String _readChallenges(Directory directory) {
    final file = File('${directory.path}/challenges.backup');
    final challenges = file.existsSync() ? file.readAsStringSync() : '';
    // broken ones would break the statistics: the backup isn't restored
    for (final row in challenges.split('|||||')) {
      if (row.isNotEmpty) YearlyChallenge.fromJSON(jsonDecode(row));
    }
    return challenges;
  }

  static void _replaceChallenges(ChallengeBloc bloc, String challenges) {
    bloc.add(const RemoveAllChallengesEvent());
    if (challenges.isNotEmpty) {
      bloc.add(RestoreChallengesEvent(challenges: challenges));
    }
  }

  static bool _extractFileToDiskSync(
      Archive archive, String archiveFilePath, String outputPath) {
    final ArchiveFile? entry = archive.find(archiveFilePath);
    if (entry == null) return false;
    final outputFilePath = path.join(outputPath, archiveFilePath);
    final output = OutputFileStream(outputFilePath);
    try {
      entry.writeContent(output);
    } catch (err) {
      return false;
    }
    output.closeSync();
    return true;
  }

  // Open the info.txt file and check the backup version
  static int? _checkInfoFileVersion(Uint8List? backupFile, Directory tmpDir) {
    if (backupFile == null) return null;

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(backupFile, throwOnError: true);
    } on ArchiveException {
      // not a zip file or a damaged one
      return null;
    }

    final ok = _extractFileToDiskSync(archive, "info.txt", tmpDir.path);
    if (!ok) return null;

    final infoFile = File('${tmpDir.path}/info.txt');
    if (!infoFile.existsSync()) return null;

    final infoFileContent = infoFile.readAsStringSync();
    final infoFileContentSplitted = infoFileContent.split('\n');

    if (infoFileContentSplitted.length < 2) return null;
    final parts = infoFileContentSplitted[1].split(': ');
    return parts.length == 2 ? int.tryParse(parts.last.trim()) : null;
  }

  // an empty folder for every restore: covers or a reading log left by
  // another backup would be taken for this one's
  static Directory _freshTmpDir() {
    final dir = Directory('${appTempDirectory.absolute.path}/restore');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    return dir;
  }
}
