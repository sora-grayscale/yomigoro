import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The longer side of a photo kept as a cover
const ownCoverLongest = 1024;

/// A photo as a JPEG to keep as a cover: upright, not larger than needed,
/// and with nothing else of it, such as where it was taken. Null when it
/// can't be read.
Uint8List? ownCoverJpeg(Uint8List photo) {
  try {
    final decoded = img.decodeImage(photo);
    if (decoded == null) return null;
    var image = img.bakeOrientation(decoded);
    final wide = image.width > image.height;
    if ((wide ? image.width : image.height) > ownCoverLongest) {
      image = img.copyResize(image,
          width: wide ? ownCoverLongest : null,
          height: wide ? null : ownCoverLongest,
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
