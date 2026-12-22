import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:archive/archive_io.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/own_covers.dart';
import 'package:openreads/logic/cubit/backup_progress_cubit.dart';
import 'package:openreads/ui/home_screen/home_screen.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:openreads/core/helpers/helpers.dart';

import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/core/helpers/backup/book_records.dart';
import 'package:openreads/core/helpers/backup/restore_plan.dart';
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

    // before the works that have them: their names are their own, so
    // nothing of the diary there is now is written over
    for (final cover in diaryCovers.entries) {
      await OwnCovers.write(cover.key, cover.value);
    }

    // the log of the books there are
    final ids = books.map((e) => e.id).whereType<int>().toSet();
    try {
      await bookCubit.replaceAllBooks(
        books,
        covers,
        log: log.where((e) => ids.contains(e.bookId)).toList(),
        memos: memos.where((e) => ids.contains(e.bookId)).toList(),
        diary: diary,
      );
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

  static Future<void> restoreLocalBackupLegacyStorage(
      BuildContext context) async {
    final tmpDir = _freshTmpDir();

    try {
      final archivePath = await BackupGeneral.openFilePicker(context);
      if (archivePath == null || !context.mounted) return;

      if (archivePath.contains('Openreads-4-')) {
        await _restoreBackupVersion4(
          context,
          archivePath: archivePath,
          tmpPath: tmpDir,
        );
      } else if (archivePath.contains('openreads_3_')) {
        await _restoreBackupVersion3(
          context,
          archivePath: archivePath,
          tmpPath: tmpDir,
        );
      } else {
        // Because file name is not always possible to read
        // backups v5 is recognized by the info.txt file
        final infoFileVersion =
            _checkInfoFileVersion(File(archivePath).readAsBytesSync(), tmpDir);
        if (infoFileVersion == 5) {
          if (!await _restoreBackupVersion5(
              context, File(archivePath).readAsBytesSync(), tmpDir)) {
            return;
          }
        } else {
          BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
          return;
        }
      }

      BackupGeneral.showInfoSnackbar(_takeRestoreMessage());

      if (context.mounted) {
        Navigator.of(context).pop();
        Navigator.of(context).pop();
      }
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
    }
  }

  static Future restoreLocalBackup(BuildContext context) async {
    final tmpDir = _freshTmpDir();

    try {
      if (Platform.isAndroid) {
        final safStream = SafStream();
        final safUtil = SafUtil();

        final pickedFile = await safUtil.pickFile();

        if (pickedFile == null) return;

        final file = await safStream.readFileBytes(pickedFile.uri);
        if (!context.mounted) return;

        // Backups v3 and v4 are recognized by their file name
        if (pickedFile.name.contains('Openreads-4-')) {
          await _restoreBackupVersion4(
            context,
            archiveFile: file,
            tmpPath: tmpDir,
          );
        } else if (pickedFile.name.contains('openreads_3_')) {
          await _restoreBackupVersion3(
            context,
            archiveFile: file,
            tmpPath: tmpDir,
          );
        } else {
          // Because file name is not always possible to read
          // backups v5 is recognized by the info.txt file
          final infoFileVersion = _checkInfoFileVersion(file, tmpDir);
          if (infoFileVersion == 5) {
            if (!await _restoreBackupVersion5(context, file, tmpDir)) {
              return;
            }
          } else {
            BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
            return;
          }
        }
      } else {
        final pickedFile = await FilePicker.pickFile();

        if (pickedFile == null) return;

        final file = await pickedFile.readAsBytes();
        if (!context.mounted) return;

        // app was ported to other platforms after backup 5 was introduced
        final infoFileVersion = _checkInfoFileVersion(file, tmpDir);
        if (infoFileVersion == null) {
          BackupGeneral.showInfoSnackbar(LocaleKeys.internal_error.tr());
          return;
        }
        if (infoFileVersion == 5) {
          if (!await _restoreBackupVersion5(context, file, tmpDir)) {
            return;
          }
        } else {
          BackupGeneral.showInfoSnackbar(LocaleKeys.backup_not_valid.tr());
          return;
        }
      }

      BackupGeneral.showInfoSnackbar(_takeRestoreMessage());

      if (context.mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const HomeScreen()),
          (Route<dynamic> route) => false,
        );
      }
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
    }
  }

  static Future<bool> _restoreBackupVersion5(
    BuildContext context,
    Uint8List archiveBytes,
    Directory tmpPath,
  ) async {
    final RestorePlan plan;
    try {
      final archive =
          ZipDecoder().decodeBytes(archiveBytes, throwOnError: true);
      extractArchiveToDiskSync(archive, tmpPath.path, throwOnError: true);
      plan = await compute(RestorePlan.read, tmpPath);
    } catch (_) {
      BackupGeneral.showInfoSnackbar(LocaleKeys.restore_invalid_data.tr());
      return false;
    }
    if (!context.mounted || !await plan.confirm(context) || !context.mounted) {
      return false;
    }
    await _replaceLibrary(plan.books, plan.covers, 0,
        log: plan.log,
        memos: plan.memos,
        diary: plan.diary,
        diaryCovers: plan.diaryCovers);
    if (context.mounted) await _restoreChallengeTargetsV4(context, tmpPath);
    return true;
  }

  static Future<void> _restoreBackupVersion4(
    BuildContext context, {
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

    final archive = ZipDecoder().decodeBytes(archiveBytes, throwOnError: true);
    extractArchiveToDiskSync(archive, tmpPath.path, throwOnError: true);

    final books = splitBookRecords(
        await File('${tmpPath.path}/books.backup').readAsString());
    if (!context.mounted) return;

    final booksCount = books.length;
    int restoredBooks = 0;

    context
        .read<BackupProgressCubit>()
        .updateString('$restoredBooks/$booksCount ${LocaleKeys.restored.tr()}');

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

        // ignore: use_build_context_synchronously
        context.read<BackupProgressCubit>().updateString(
            '$restoredBooks/$booksCount ${LocaleKeys.restored.tr()}');
      } catch (e) {
        skipped++;
      }
    }

    await _replaceLibrary(newBooks, covers, skipped);

    // ignore: use_build_context_synchronously
    await _restoreChallengeTargetsV4(context, tmpPath);
  }

  static Future<void> _restoreBackupVersion3(
    BuildContext context, {
    String? archivePath,
    Uint8List? archiveFile,
    required Directory tmpPath,
  }) async {
    late Uint8List archiveBytes;
    try {
      if (archivePath != null) {
        archiveBytes = File(archivePath).readAsBytesSync();
      } else if (archiveFile != null) {
        archiveBytes = archiveFile;
      } else {
        return;
      }

      final archive =
          ZipDecoder().decodeBytes(archiveBytes, throwOnError: true);

      extractArchiveToDiskSync(archive, tmpPath.path, throwOnError: true);

      final booksDB = await openDatabase(path.join(tmpPath.path, 'books.sql'));
      final result = await booksDB.query("Book");

      final List<BookFromBackupV3> books = result.isNotEmpty
          ? result.map((item) => BookFromBackupV3.fromJson(item)).toList()
          : [];

      // nothing to restore: the library isn't emptied for it
      if (books.isEmpty) throw Exception(LocaleKeys.backup_not_valid.tr());

      final booksCount = books.length;
      int restoredBooks = 0;

      // ignore: use_build_context_synchronously
      context.read<BackupProgressCubit>().updateString(
          '$restoredBooks/$booksCount ${LocaleKeys.restored.tr()}');

      await bookCubit.removeAllBooks();
      await ReadingLog.load();

      for (var book in books) {
        // ignore: use_build_context_synchronously
        await _addBookFromBackupV3(context, book);

        restoredBooks += 1;
        // ignore: use_build_context_synchronously
        context.read<BackupProgressCubit>().updateString(
            '$restoredBooks/$booksCount ${LocaleKeys.restored.tr()}');
      }

      bookCubit.getAllBooksByStatus();
      bookCubit.getAllBooks();

      // ignore: use_build_context_synchronously
      await _restoreChallengeTargetsFromBackup3(context, tmpPath);

      await Future.delayed(const Duration(seconds: 2));
    } catch (e) {
      BackupGeneral.showInfoSnackbar(e.toString());
    }
  }

  static Future<void> _restoreChallengeTargetsFromBackup3(
      BuildContext context, Directory tmpPath) async {
    if (!context.mounted) return;
    if (!File(path.join(tmpPath.path, 'years.sql')).existsSync()) return;

    final booksDB = await openDatabase(path.join(tmpPath.path, 'years.sql'));
    final result = await booksDB.query("Year");

    final List<YearFromBackupV3>? years = result.isNotEmpty
        ? result.map((item) => YearFromBackupV3.fromJson(item)).toList()
        : null;

    if (!context.mounted) return;
    BlocProvider.of<ChallengeBloc>(context).add(
      const RemoveAllChallengesEvent(),
    );

    String newChallenges = '';

    if (years == null) return;

    for (var year in years) {
      if (newChallenges.isEmpty) {
        if (year.year != null) {
          final newJson = json
              .encode(YearlyChallenge(
                year: int.parse(year.year!),
                books: year.yearChallengeBooks,
                pages: year.yearChallengePages,
              ).toJSON())
              .toString();

          newChallenges = [
            newJson,
          ].join('|||||');
        }
      } else {
        final splittedNewChallenges = newChallenges.split('|||||');

        final newJson = json
            .encode(YearlyChallenge(
              year: int.parse(year.year!),
              books: year.yearChallengeBooks,
              pages: year.yearChallengePages,
            ).toJSON())
            .toString();

        splittedNewChallenges.add(newJson);

        newChallenges = splittedNewChallenges.join('|||||');
      }
    }

    BlocProvider.of<ChallengeBloc>(context).add(
      RestoreChallengesEvent(
        challenges: newChallenges,
      ),
    );
  }

  static Future<void> _addBookFromBackupV3(
      BuildContext context, BookFromBackupV3 book) async {
    final blurHash = await createBlurHash(book.bookCoverImg);
    final newBook = Book.fromBookFromBackupV3(book, blurHash);

    Uint8List? cover;
    if (newBook.cover != null) {
      cover = newBook.cover;
      newBook.hasCover = true;
      newBook.cover = null;
    }

    await bookCubit.addBook(
      newBook,
      refreshBooks: false,
      cover: cover,
    );
  }

  static Future<void> _restoreChallengeTargetsV4(
    BuildContext context,
    Directory tmpPath,
  ) async {
    if (!context.mounted) return;

    if (File('${tmpPath.path}/challenges.backup').existsSync()) {
      final challengesData =
          File('${tmpPath.path}/challenges.backup').readAsStringSync();

      BlocProvider.of<ChallengeBloc>(context).add(
        const RemoveAllChallengesEvent(),
      );

      BlocProvider.of<ChallengeBloc>(context).add(
        RestoreChallengesEvent(
          challenges: challengesData,
        ),
      );
    } else {
      BlocProvider.of<ChallengeBloc>(context).add(
        const RemoveAllChallengesEvent(),
      );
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
