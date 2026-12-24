import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/core/helpers/series_parser.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';

/// A series whose next volume can be looked for
class SeriesToCheck {
  SeriesToCheck({
    required this.key,
    required this.seriesKeys,
    required this.title,
    required this.author,
    required this.latestVolume,
    required this.volumesInLibrary,
    this.from,
  });

  // the key of the series, as its group in the library
  final String key;

  // the key of the series, and the keys of the titles of its books,
  // which differ for a series named by hand
  final Set<String> seriesKeys;

  // the title as in the books, to search for
  final String title;

  // the first author, as NDL Search finds books by one name
  final String author;
  final double latestVolume;

  // wanted volumes too, they don't need to be found
  final Set<double> volumesInLibrary;

  // the year of the newest volume with a release date, e.g. "2024"
  final String? from;
}

/// The series that aren't complete, with numbered volumes that are owned,
/// the most recently added first
List<SeriesToCheck> seriesToCheck(Iterable<Book> library) {
  final result = <MapEntry<DateTime, SeriesToCheck>>[];

  for (final group in findSeries(library).values) {
    if (SeriesProgress(group.books).completed) continue;
    final series = _seriesOf(group);
    if (series == null) continue;

    result.add(MapEntry(
      group.books
          .map((e) => e.dateAdded)
          .reduce((a, b) => a.isAfter(b) ? a : b),
      series,
    ));
  }

  result.sort((a, b) => b.key.compareTo(a.key));
  return result.map((e) => e.value).toList();
}

/// The series of [seriesBooks], the books of one series as its screen has
/// them, to look its volumes up: complete or not. Null when no numbered
/// volume is owned, as nothing says what to look for then.
SeriesToCheck? seriesToLookUp(List<Book> seriesBooks) {
  final groups = findSeries(seriesBooks).values;
  return groups.isEmpty ? null : _seriesOf(groups.first);
}

SeriesToCheck? _seriesOf(SeriesGroup group) {
  final owned = group.books
      .where((e) =>
          !hasTag(e, wantTag) &&
          e.seriesInfo.kind == VolumeKind.number &&
          e.seriesInfo.volume != null)
      .toList();
  if (owned.isEmpty) return null;

  owned.sort((a, b) => a.seriesInfo.volume!.compareTo(b.seriesInfo.volume!));
  final latest = owned.last;

  // the titles of the books, not a series name set by hand
  final parsed = [
    for (final book in group.books)
      parseSeriesInfo(
        title: book.title,
        subtitle: book.subtitle,
        author: book.author,
      ),
  ];
  final latestParsed = parseSeriesInfo(
    title: latest.title,
    subtitle: latest.subtitle,
    author: latest.author,
  );

  return SeriesToCheck(
    key: group.key,
    seriesKeys: {
      group.key,
      for (final info in parsed)
        if (info.seriesKey != null) info.seriesKey!,
    },
    title:
        latestParsed.seriesKey != null ? latestParsed.baseTitle : group.title,
    author: firstAuthor(latest.author),
    latestVolume: latest.seriesInfo.volume!,
    volumesInLibrary:
        group.books.map((e) => e.seriesInfo.volume).whereType<double>().toSet(),
    from: _newestYear(owned),
  );
}

// a year only, which NDL Search takes for sure, and books released in the
// year of the newest volume with a date are all found
String? _newestYear(List<Book> books) {
  String? newest;
  for (final book in books) {
    final date = book.publicationDate;
    if (date == null || !RegExp(r'^\d{4}').hasMatch(date)) continue;
    final year = date.substring(0, 4);
    if (newest == null || year.compareTo(newest) > 0) newest = year;
  }
  return newest;
}

/// The first volume after the latest one in the library that isn't in it,
/// from the books found, preferring one with an ISBN
NDLSearchResult? findNextVolume(
  SeriesToCheck series,
  List<NDLSearchResult> found, {
  bool Function(NDLSearchResult result, double volume)? skip,
}) =>
    findNextVolumeNumbered(series, found, skip: skip)?.value;

/// As [findNextVolume], with the number of the volume
MapEntry<double, NDLSearchResult>? findNextVolumeNumbered(
  SeriesToCheck series,
  List<NDLSearchResult> found, {
  bool Function(NDLSearchResult result, double volume)? skip,
}) {
  NDLSearchResult? next;
  double? nextVolume;

  for (final result in found) {
    final volume = volumeOf(series, result);
    if (volume == null ||
        volume <= series.latestVolume ||
        series.volumesInLibrary.contains(volume) ||
        (skip != null && skip(result, volume))) {
      continue;
    }

    final isSmaller = nextVolume == null || volume < nextVolume;
    final hasISBNInstead =
        volume == nextVolume && next?.isbn == null && result.isbn != null;
    if (isSmaller || hasISBNInstead) {
      next = result;
      nextVolume = volume;
    }
  }

  return next == null ? null : MapEntry(nextVolume!, next);
}

/// Every numbered volume of the series among the books found, by its
/// number, e.g. to add volumes 2 to 36 with their ISBNs. Of a volume found
/// twice (a new edition, a record without an ISBN) the one with an ISBN
/// is kept, and of two with one the first, which NDL Search ranks higher.
Map<double, NDLSearchResult> findVolumesNumbered(
  SeriesToCheck series,
  List<NDLSearchResult> found,
) {
  final volumes = <double, NDLSearchResult>{};
  for (final result in found) {
    final volume = volumeOf(series, result);
    if (volume == null) continue;
    final known = volumes[volume];
    if (known == null || (known.isbn == null && result.isbn != null)) {
      volumes[volume] = result;
    }
  }
  return volumes;
}

/// The number of the volume of the series that [result] is, null when it
/// is another book (a guide, a side story, another series)
double? volumeOf(SeriesToCheck series, NDLSearchResult result) {
  // books without an author are matched by the title
  final titleKeys = series.seriesKeys.map(_titlePart).toSet();

  // any of the authors, as the order of authors (e.g. 原作, 作画) differs
  final authors = result.authors.isNotEmpty ? result.authors : [''];
  SeriesInfo? info;
  for (final author in authors) {
    final candidate = parseSeriesInfo(
      title: result.title,
      subtitle: result.subtitle,
      author: author,
    );
    final key = candidate.seriesKey;
    if (key == null) continue;

    final matches = result.authors.isEmpty
        ? titleKeys.contains(_titlePart(key))
        : series.seriesKeys.contains(key);
    if (matches) {
      info = candidate;
      break;
    }
  }

  if (info == null || info.kind != VolumeKind.number) return null;
  return info.volume;
}

String _titlePart(String seriesKey) => seriesKey.split('\u0000').first;
