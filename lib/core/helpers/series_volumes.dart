import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// The most volumes added at once
const maxVolumesAdded = 200;

/// Numbered volumes of the series, made from the nearest volume with
/// only the volume changed. A volume in [found] (what NDL Search has of
/// the series, by volume number) brings its ISBN, publisher, pages and
/// date, so its cover can be got; the others have no ISBN or cover.
/// Volumes in the library are left out.
List<Book> volumesToAdd(
  List<Book> seriesBooks, {
  required int from,
  required int to,
  required BookStatus status,
  required bool wanted,
  required DateTime now,
  Map<double, NDLSearchResult> found = const {},
}) {
  final numbered = seriesBooks
      .where((e) =>
          e.seriesInfo.kind == VolumeKind.number &&
          e.seriesInfo.seriesKey != null &&
          e.seriesInfo.volume != null)
      .toList();
  if (numbered.isEmpty || from < 1 || to < from) return const [];

  final owned = numbered.map((e) => e.seriesInfo.volume!).toSet();
  final books = <Book>[];

  for (var volume = from;
      volume <= to && books.length < maxVolumesAdded;
      volume++) {
    if (owned.contains(volume.toDouble())) continue;

    final template = _nearest(numbered, volume);
    final title = '${template.seriesInfo.baseTitle} $volume';
    final info = parseSeriesInfo(
      title: title,
      subtitle: null,
      author: template.author,
    );
    // e.g. a series named by hand, or a name ending in a number,
    // is kept as set by hand
    final parsesBack = info.seriesKey == template.seriesInfo.seriesKey &&
        info.volume == volume;

    // e.g. マンガ is kept
    final tags = joinTags([
      ...tagsOf(template).where((e) => e != completedTag && e != wantTag),
      if (wanted) wantTag,
    ]);

    final record = found[volume.toDouble()];
    books.add(Book(
      title: title,
      author: template.author,
      status: status,
      publisher: record?.publisher ?? template.publisher,
      tags: tags,
      bookFormat: template.bookFormat,
      readings: [],
      dateAdded: now,
      dateModified: now,
      isbn: record?.isbn,
      pages: record?.pages,
      publicationYear: record?.publicationYear,
      publicationDate: record?.publicationDate,
      titleReading: template.titleReading,
      authorReading: template.authorReading,
      label: template.label,
      seriesName: parsesBack ? null : template.seriesInfo.baseTitle,
      seriesVolume: parsesBack ? null : volume.toDouble(),
    ));
  }

  return books;
}

/// The first volume not in the library after the last one, e.g. 4 for 1-3
int nextVolumeToAdd(List<Book> seriesBooks) {
  final volumes = seriesBooks
      .where((e) => e.seriesInfo.kind == VolumeKind.number)
      .map((e) => e.seriesInfo.volume)
      .whereType<double>();
  if (volumes.isEmpty) return 1;
  return volumes.reduce((a, b) => a > b ? a : b).floor() + 1;
}

Book _nearest(List<Book> books, int volume) {
  Book? nearest;
  double? distance;
  for (final book in books) {
    final d = (book.seriesInfo.volume! - volume).abs();
    if (distance == null || d < distance) {
      nearest = book;
      distance = d;
    }
  }
  return nearest!;
}
