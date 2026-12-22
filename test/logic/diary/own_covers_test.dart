import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:openreads/core/helpers/backup/restore_plan.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/own_covers.dart';

void main() {
  late Directory folder;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('own-covers');
    OwnCovers.directory = Directory('${folder.path}/diary_covers');
    DiaryCovers.enabled.value = false;
    addTearDown(() {
      OwnCovers.directory = null;
      folder.deleteSync(recursive: true);
    });
  });

  final photo = img.Image(width: 1500, height: 3000);
  photo.exif.imageIfd.orientation = 6;
  photo.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
  final jpeg = img.encodeJpg(photo);

  test('a photo is kept upright, small, and without where it was taken', () {
    expect(img.decodeJpgExif(jpeg)!.isEmpty, isFalse);
    final kept = ownCoverJpeg(jpeg)!;
    final read = img.decodeJpg(kept)!;
    expect([read.width, read.height], [1024, 512]);
    final exif = img.decodeJpgExif(kept);
    expect(exif == null || exif.isEmpty, isTrue);
    expect(latin1.decode(kept).contains('Exif'), isFalse);
    expect(ownCoverJpeg(Uint8List.fromList([1, 2, 3])), isNull);
    expect(ownCoverJpeg(Uint8List(0)), isNull);
  });

  test('it is shown with covers off, but not for a friend\'s work', () async {
    final name = await OwnCovers.add(jpeg);
    final work = <String, Object?>{'title': 'x', 'cover': name};
    expect(DiaryCovers.known(work)!.source, coverOwn);
    expect((await DiaryCovers.of(work))!.file.existsSync(), isTrue);
    expect(DiaryCovers.known({...work, DiaryCovers.ofFriend: true}), isNull);
    // a file that is gone: as if none was chosen
    OwnCovers.of(work)!.deleteSync();
    expect(DiaryCovers.known(work), isNull);
    expect(await DiaryCovers.of(work), isNull);
  });

  test('only old pictures of no work are deleted', () async {
    final used = await OwnCovers.add(jpeg);
    final unused = await OwnCovers.add(jpeg);
    final fresh = await OwnCovers.add(jpeg);
    File file(String name) => File('${OwnCovers.directory!.path}/$name.jpg');
    final old = DateTime.now().subtract(const Duration(hours: 2));
    for (final name in [used, unused]) {
      file(name).setLastModifiedSync(old);
    }
    expect(Diary.isLoaded, isFalse);
    await OwnCovers.sweep();
    expect(file(unused).existsSync(), isTrue, reason: 'diary not read yet');

    Diary.markLoaded();
    Diary.current.value = DiaryFile([
      {'id': 'a', 'title': 'x', 'cover': used}
    ], const []);
    addTearDown(() => Diary.current.value = const DiaryFile([], []));
    await OwnCovers.sweep();
    expect(file(used).existsSync(), isTrue);
    expect(file(unused).existsSync(), isFalse);
    expect(file(fresh).existsSync(), isTrue);
  });

  test('a backup is read with the covers there are', () {
    const there = '0b8f3c52-6a1d-4e57-9c3b-2f4d5e6a7b8c';
    const gone = '1b8f3c52-6a1d-4e57-9c3b-2f4d5e6a7b8c';
    const broken = '2b8f3c52-6a1d-4e57-9c3b-2f4d5e6a7b8c';
    DiaryRow work(int n, String cover) => {
          'id': '00000000-0000-4000-8000-00000000000$n',
          'kind': 'movie',
          'title': 'x',
          'cover': cover,
          'created': '2026-12-01T00:00:00Z',
          'updated': '2026-12-01T00:00:00Z',
        };
    final backup = Directory('${folder.path}/backup/diary_covers')
      ..createSync(recursive: true);
    File('${backup.path}/$there.jpg').writeAsBytesSync(jpeg);
    File('${backup.path}/$broken.jpg').writeAsBytesSync([1, 2]);
    File('${backup.parent.path}/books.backup').writeAsStringSync('');
    File('${backup.parent.path}/$diaryFileName').writeAsStringSync(DiaryFile([
      work(1, there),
      work(2, gone),
      work(3, '../books'),
      work(4, broken),
    ], const []).toText());
    final plan = RestorePlan.read(backup.parent);
    final works = plan.diary!.works;
    // under a new name, so no picture of the phone is written over
    expect(plan.diaryCovers.keys.single, isNot(there));
    expect(works[0]['cover'], plan.diaryCovers.keys.single);
    expect(plan.diaryCovers.values.single, jpeg);
    expect(plan.missingCovers, 2);
    expect(works, hasLength(4));
    expect(works[1].containsKey('cover'), isFalse);
    expect(works[3].containsKey('cover'), isFalse);
  });
}
