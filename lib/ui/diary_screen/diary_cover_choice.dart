import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/own_cover_jpeg.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';

/// Gets a picture of [source] cut to the shape of a cover, null when the
/// user went back. Replaced in tests.
@visibleForTesting
Future<Uint8List?> Function(BuildContext context, ImageSource source)
    pickCoverPicture = _pick;

Future<Uint8List?> _pick(BuildContext context, ImageSource source) async {
  final photo =
      await ImagePicker().pickImage(source: source, requestFullMetadata: false);
  if (photo == null) return null;
  final bytes = await _take(photo.path);
  if (!context.mounted) return null;
  // covers are shown 2 by 3: what is cut out is what is seen
  final cut = await cropImage(context, bytes,
      shape: const CropAspectRatio(ratioX: 2, ratioY: 3));
  return cut == null ? null : _take(cut.path);
}

/// Reads a copy made for the app, and leaves no photo behind. On a computer
/// the file is the user's own.
Future<Uint8List> _take(String path) async {
  final file = File(path);
  final bytes = await file.readAsBytes();
  if (Platform.isAndroid || Platform.isIOS) {
    try {
      await file.delete();
    } catch (_) {
      // the system empties the cache
    }
  }
  return bytes;
}

enum _Choice { camera, photos, remove }

/// Asks for a picture of the user's own as the cover of [work], or to take
/// theirs away
Future<void> chooseDiaryCover(BuildContext context, DiaryRow work) async {
  final id = work['id'] as String;
  final own = await DiaryCovers.ownOf(id) != null;
  if (!context.mounted) return;
  final choice = await showModalBottomSheet<_Choice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final style = DiaryText(context);
      Widget row(_Choice choice, IconData icon, String title, [String? note]) =>
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: note == null ? null : Text(note),
            onTap: () => Navigator.pop(context, choice),
          );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    DiaryCoverImage(work: work, width: 48),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(LocaleKeys.diary_cover_change.tr(),
                              style: style.title),
                          Text('${work['title']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: style.meta),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              row(_Choice.camera, Icons.photo_camera_outlined,
                  LocaleKeys.diary_cover_camera.tr()),
              row(_Choice.photos, Icons.photo_library_outlined,
                  LocaleKeys.diary_cover_photos.tr()),
              if (own)
                row(
                    _Choice.remove,
                    Icons.hide_image_outlined,
                    LocaleKeys.diary_cover_remove.tr(),
                    LocaleKeys.diary_cover_remove_note.tr()),
            ],
          ),
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return;

  Uint8List? jpeg;
  if (choice != _Choice.remove) {
    try {
      final picture = await pickCoverPicture(context,
          choice == _Choice.camera ? ImageSource.camera : ImageSource.gallery);
      if (picture == null) return;
      jpeg = await compute(ownCoverJpeg, picture);
    } on PlatformException catch (_) {
      showDiarySnackBar(choice == _Choice.camera
          ? LocaleKeys.camera_error.tr()
          : LocaleKeys.diary_cover_failed.tr());
      return;
    } catch (_) {
      // told below
    }
    if (jpeg == null) {
      showDiarySnackBar(LocaleKeys.diary_cover_failed.tr());
      return;
    }
  }
  await _change(id, jpeg);
}

/// Gives the work a cover, or takes it away for null, with an undo
Future<void> _change(String id, Uint8List? jpeg) async {
  // deleted meanwhile
  if (Diary.work(id) == null) return;
  final Uint8List? before;
  final DateTime? now;
  try {
    before = await (await DiaryCovers.ownOf(id))?.file.readAsBytes();
    await _set(id, jpeg);
    now = (await DiaryCovers.ownOf(id))?.found;
  } catch (_) {
    showDiarySnackBar(LocaleKeys.diary_cover_failed.tr());
    return;
  }
  showDiarySnackBar(
      jpeg == null
          ? LocaleKeys.diary_cover_removed.tr()
          : LocaleKeys.diary_cover_changed.tr(), undo: () async {
    // not over one that came since, nor for a work that's gone
    if (Diary.work(id) == null) return;
    if ((await DiaryCovers.ownOf(id))?.found != now) return;
    await _set(id, before);
  });
}

Future<void> _set(String id, Uint8List? jpeg) =>
    jpeg == null ? DiaryCovers.removeOwn(id) : DiaryCovers.setOwn(id, jpeg);

/// Opens the cover of [work] large, or asks for one when it has none
Future<void> openDiaryCover(BuildContext context, DiaryRow work,
        {required String from}) =>
    DiaryCovers.known(work) == null
        ? chooseDiaryCover(context, work)
        : showDiaryCover(context, work, from: from, onChange: () {
            if (context.mounted) chooseDiaryCover(context, work);
          });
