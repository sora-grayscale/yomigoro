import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';

/// The pictures the user chose as covers of works (自分の表紙), files of the
/// app and of its backups. Every picture has a name of its own, which the
/// work keeps as its "cover": another one never takes the place of a file,
/// so undoing, and a restore that stops halfway, need nothing of the files.
/// Those of no work are deleted by [sweep].
class OwnCovers {
  OwnCovers._();

  /// The folder in the documents of the app, and in a backup
  static const folder = 'diary_covers';

  /// Set when the app starts; without it there are no pictures
  static Directory? directory;

  /// The longer side of a picture kept
  static const _longest = 1024;

  /// A picture not of any work is kept this long, for an undo or a restore
  /// that goes on
  static const _keptFor = Duration(hours: 1);

  static File? _file(String name) {
    final directory = OwnCovers.directory;
    return directory == null || name.isEmpty
        ? null
        : File('${directory.path}/$name.jpg');
  }

  /// The picture of [work], null if it has none or its file is gone
  static File? of(DiaryRow work) {
    final file = _file(diaryOwnCover(work));
    return file != null && file.existsSync() ? file : null;
  }

  /// Keeps [picture] and returns the name for the work; throws when it's
  /// not a picture
  static Future<String> add(Uint8List picture) async {
    final jpeg = await compute(ownCoverJpeg, picture);
    if (jpeg == null) throw const FormatException('Not a picture');
    final name = Diary.newId();
    await write(name, jpeg);
    return name;
  }

  /// Writes a picture under its name, whole or not at all
  static Future<void> write(String name, Uint8List jpeg) async {
    final file = _file(name);
    if (file == null) throw StateError('No folder for covers');
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(jpeg, flush: true);
    await part.rename(file.path);
  }

  /// Gives the work [id] the picture [name], or none for ''. Only the cover
  /// of the work as it is now is changed. Returns the one it had.
  static Future<String?> choose(String id, String name) async {
    final work = Diary.work(id);
    if (work == null) return null;
    final row = {...work, 'updated': Diary.now()}..remove('cover');
    if (name.isNotEmpty) row['cover'] = name;
    await Diary.save(work: row);
    return diaryOwnCover(work);
  }

  /// Deletes pictures no work has any more. Only once the diary was read:
  /// one not read yet has no works at all.
  static Future<void> sweep() async {
    final directory = OwnCovers.directory;
    if (directory == null || !Diary.isLoaded) return;
    try {
      if (!await directory.exists()) return;
      final before = DateTime.now().subtract(_keptFor);
      await for (final file in directory.list()) {
        if (file is! File) continue;
        if ((await file.lastModified()).isAfter(before)) continue;
        final used = {
          for (final work in Diary.current.value.works)
            '${diaryOwnCover(work)}.jpg'
        };
        if (!used.contains(file.uri.pathSegments.last)) await file.delete();
      }
    } catch (_) {
      // next time
    }
  }

  @visibleForTesting
  static int get longest => _longest;
}

/// [picture] as a JPEG to keep: upright, not larger than needed, and with
/// nothing else of the photo, such as where it was taken. Null when it
/// can't be read.
Uint8List? ownCoverJpeg(Uint8List picture) {
  try {
    final decoded = img.decodeImage(picture);
    if (decoded == null) return null;
    var image = img.bakeOrientation(decoded);
    if (image.width > OwnCovers._longest || image.height > OwnCovers._longest) {
      image = image.width > image.height
          ? img.copyResize(image,
              width: OwnCovers._longest,
              interpolation: img.Interpolation.average)
          : img.copyResize(image,
              height: OwnCovers._longest,
              interpolation: img.Interpolation.average);
    }
    image
      ..exif = img.ExifData()
      ..iccProfile = null
      ..textData = null;
    return img.encodeJpg(image, quality: 85);
  } catch (_) {
    return null;
  }
}
