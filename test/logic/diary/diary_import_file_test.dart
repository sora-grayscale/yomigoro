import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_import_file.dart';
import 'package:openreads/logic/diary/diary_rules.dart';

// the smallest thing that passes for a JPEG
final _jpeg = [0xff, 0xd8, 0xff, 0xe0, ...utf8.encode('poster')];

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach(
      (name, bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _works = '{"version":1,"works":[{"kind":"movie","title":"レオン",'
    '"cover":"covers/leon.jpg"}]}';

void main() {
  test('an archive gives the works and the covers they name', () {
    final file = DiaryImportFile.read(_zip({
      'works.json': utf8.encode(_works),
      'covers/leon.jpg': _jpeg,
    }));
    expect(file.rows.single['title'], 'レオン');
    expect(file.covers['covers/leon.jpg'], _jpeg);
  });

  test('an archive made of a folder works too', () {
    final file = DiaryImportFile.read(_zip({
      'works.json': utf8.encode(_works),
      './covers/leon.jpg': _jpeg,
    }));
    expect(file.covers.keys, ['covers/leon.jpg']);
  });

  test('JSON alone is fine, without covers', () {
    final file = DiaryImportFile.read(Uint8List.fromList(utf8
        .encode('{"version":1,"works":[{"kind":"anime","title":"ピンポン"}]}')));
    expect(file.rows.single['kind'], 'anime');
    expect(file.covers, isEmpty);
  });

  test('a cover named but not there, or not an image, is an error at the work',
      () {
    for (final files in [
      {'works.json': utf8.encode(_works)},
      {'works.json': utf8.encode(_works), 'covers/leon.jpg': utf8.encode('x')},
    ]) {
      expect(
        () => DiaryImportFile.read(_zip(files)),
        throwsA(isA<DiaryError>()
            .having((e) => e.code, 'code', DiaryError.invalidCover)
            .having((e) => e.id, 'id', 0)),
      );
    }
  });

  test('an archive without works.json, or not an archive, is invalid', () {
    for (final bytes in [
      _zip({'covers/leon.jpg': _jpeg}),
      Uint8List.fromList([0x50, 0x4b, 1, 2, 3]),
      Uint8List.fromList(utf8.encode('nothing')),
    ]) {
      expect(
        () => DiaryImportFile.read(bytes),
        throwsA(isA<DiaryError>()
            .having((e) => e.code, 'code', DiaryError.invalidJson)),
      );
    }
  });
}
