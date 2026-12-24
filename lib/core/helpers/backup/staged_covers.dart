import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

/// The covers of a backup, all written beside those of the library before
/// anything is replaced: with no room for them the library stays as it was.
class StagedCovers {
  StagedCovers._(this._directory);

  final Directory _directory;
  final _staged = <int>[];

  static final _ofBook = RegExp(r'^(\d+)\.jpg$');

  static Directory _folderIn(Directory directory) =>
      Directory(path.join(directory.path, 'restored_covers'));

  Directory get _folder => _folderIn(_directory);
  File _file(int index) => File(path.join(_folder.path, '$index.jpg'));

  File get _pending => File('${_booksIn(_directory).path}.part');

  /// The books the covers are of, there once the library was replaced
  static File _booksIn(Directory directory) =>
      File(path.join(_folderIn(directory).path, 'books.json'));

  /// The book of each of [covers] has the id at the same place in [ids]
  static Future<StagedCovers> write(
      Directory directory, List<int> ids, List<Uint8List?> covers) async {
    final staged = StagedCovers._(directory);
    await staged.discard();
    await staged._folder.create(recursive: true);
    try {
      for (var i = 0; i < covers.length; i++) {
        final cover = covers[i];
        if (cover == null) continue;
        await staged._file(i).writeAsBytes(cover, flush: true);
        staged._staged.add(i);
      }
      // so that once the books are replaced nothing is written any more,
      // which there could be no room for
      await staged._pending.writeAsString(
          jsonEncode({for (final i in staged._staged) '$i': ids[i]}),
          flush: true);
    } catch (_) {
      await staged.discard();
      rethrow;
    }
    return staged;
  }

  /// In place of the covers there were, which are of other books
  Future<void> putInPlace() async {
    await _pending.rename(_booksIn(_directory).path);
    await finish(_directory);
  }

  /// Goes on with what was begun by [putInPlace], also when the app was
  /// closed in the middle of it. Of a restore that didn't come so far
  /// nothing is taken.
  static Future<void> finish(Directory directory) async {
    final folder = _folderIn(directory);
    if (!await folder.exists()) return;
    final books = _booksIn(directory);
    if (await books.exists()) {
      final ids = (jsonDecode(await books.readAsString()) as Map)
          .cast<String, int>()
          .map((index, id) =>
              MapEntry(File(path.join(folder.path, '$index.jpg')), id));
      // those no longer in the folder were put in place already
      final done = {
        for (final cover in ids.entries)
          if (!await cover.key.exists()) cover.value,
      };
      await for (final file in directory.list()) {
        final id = _ofBook.firstMatch(path.basename(file.path))?.group(1);
        if (file is File && id != null && !done.contains(int.parse(id))) {
          await file.delete();
        }
      }
      for (final cover in ids.entries) {
        if (done.contains(cover.value)) continue;
        await cover.key.rename(path.join(directory.path, '${cover.value}.jpg'));
      }
    }
    await folder.delete(recursive: true);
  }

  Future<void> discard() async {
    if (await _folder.exists()) await _folder.delete(recursive: true);
  }
}
