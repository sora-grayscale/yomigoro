import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

/// The covers of a backup, all written beside those of the library before
/// anything is replaced: with no room for them the library stays as it was.
class StagedCovers {
  StagedCovers._(this._directory, this._folder, this._staged);

  final Directory _directory;
  final Directory _folder;
  final List<File?> _staged;

  static final _ofBook = RegExp(r'^\d+\.jpg$');

  static Future<StagedCovers> write(
      Directory directory, List<Uint8List?> covers) async {
    final folder = Directory(path.join(directory.path, 'restored_covers'));
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    final staged = StagedCovers._(directory, folder, []);
    try {
      for (var i = 0; i < covers.length; i++) {
        final cover = covers[i];
        staged._staged.add(cover == null
            ? null
            : await File(path.join(folder.path, '$i.jpg'))
                .writeAsBytes(cover, flush: true));
      }
    } catch (_) {
      await staged.discard();
      rethrow;
    }
    return staged;
  }

  /// In place of the covers there were, which are of other books. The book
  /// of each has the id at the same place in [ids].
  Future<void> putInPlace(List<int> ids) async {
    await for (final file in _directory.list()) {
      if (file is File && _ofBook.hasMatch(path.basename(file.path))) {
        await file.delete();
      }
    }
    for (var i = 0; i < _staged.length; i++) {
      await _staged[i]?.rename(path.join(_directory.path, '${ids[i]}.jpg'));
    }
    await discard();
  }

  Future<void> discard() async {
    if (await _folder.exists()) await _folder.delete(recursive: true);
  }
}
