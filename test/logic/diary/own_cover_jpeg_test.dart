import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:openreads/logic/diary/diary_import.dart';
import 'package:openreads/logic/diary/own_cover_jpeg.dart';

void main() {
  test('a photo is kept upright, small, and without where it was taken', () {
    final photo = img.Image(width: 1500, height: 3000);
    photo.exif.imageIfd.orientation = 6;
    photo.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
    final jpeg = img.encodeJpg(photo);
    expect(img.decodeJpgExif(jpeg)!.isEmpty, isFalse);

    final kept = ownCoverJpeg(jpeg)!;
    final read = img.decodeJpg(kept)!;
    expect([read.width, read.height], [1024, 512]);
    expect(latin1.decode(kept).contains('Exif'), isFalse);
    // one a file of works may have too
    expect(validDiaryCover(kept), isTrue);
    expect(ownCoverJpeg(Uint8List.fromList([1, 2, 3])), isNull);
    expect(ownCoverJpeg(Uint8List(0)), isNull);
  });
}
