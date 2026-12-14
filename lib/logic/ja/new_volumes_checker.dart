import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:openreads/core/helpers/new_volumes.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A next volume found for a series, kept until it's added or hidden
class FoundVolume {
  const FoundVolume({
    required this.seriesKey,
    required this.volume,
    required this.title,
    this.subtitle,
    this.isbn,
    this.publicationDate,
    this.publisher,
  });

  factory FoundVolume.of(
    SeriesToCheck series,
    double volume,
    NDLSearchResult result,
  ) =>
      FoundVolume(
        seriesKey: series.key,
        volume: volume,
        title: result.title,
        subtitle: result.subtitle,
        isbn: result.isbn,
        publicationDate: result.publicationDate,
        publisher: result.publisher,
      );

  final String seriesKey;
  final double volume;
  final String title;
  final String? subtitle;
  final String? isbn;
  // e.g. "2024-10" or "2026-04-15"
  final String? publicationDate;
  final String? publisher;

  /// What it's hidden by: the series and volume, and the ISBN too, so it
  /// stays hidden when NDL Search has another record of it
  List<String> get ids => [
        '$seriesKey\u0000${_number(volume)}',
        if (isbn != null) isbn!,
      ];

  static String _number(double volume) => volume == volume.truncateToDouble()
      ? volume.toStringAsFixed(0)
      : '$volume';

  /// The same volume of the same series
  bool isSameAs(FoundVolume other) =>
      seriesKey == other.seriesKey && volume == other.volume;

  /// Not out yet on [now]: NDL Search has books some days before they
  /// are. A date of a month only ("2027-01") is upcoming in a later month.
  bool isUpcoming(DateTime now) {
    final match = RegExp(r'^(\d{4})-(\d{2})(?:-(\d{2}))?$')
        .firstMatch(publicationDate ?? '');
    if (match == null) return false;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    if (m < 1 || m > 12) return false;
    if (match.group(3) == null) {
      return y > now.year || (y == now.year && m > now.month);
    }
    final d = int.parse(match.group(3)!);
    final day = DateTime(y, m, d);
    // e.g. 2027-02-31, which DateTime would take for March
    if (day.month != m || day.day != d) return false;
    return day.isAfter(DateTime(now.year, now.month, now.day));
  }

  Map<String, Object> toJSON() => {
        'series': seriesKey,
        'volume': volume,
        'title': title,
        if (subtitle != null) 'subtitle': subtitle!,
        if (isbn != null) 'isbn': isbn!,
        if (publicationDate != null) 'date': publicationDate!,
        if (publisher != null) 'publisher': publisher!,
      };

  static FoundVolume? fromJSON(Object? json) {
    if (json is! Map) return null;
    final series = json['series'];
    final volume = json['volume'];
    final title = json['title'];
    if (series is! String || volume is! num || title is! String) return null;
    String? text(String key) => json[key] is String ? json[key] : null;
    return FoundVolume(
      seriesKey: series,
      volume: volume.toDouble(),
      title: title,
      subtitle: text('subtitle'),
      isbn: text('isbn'),
      publicationDate: text('date'),
      publisher: text('publisher'),
    );
  }
}

/// Looks for the next volumes of the series that aren't complete.
/// It lives as long as the app, so a check goes on when the page is left,
/// and only one check runs at a time (NDL Search limits simultaneous
/// requests). What was found, and when each series was checked, is kept
/// on the phone: a check stopped halfway goes on from there the next time.
class NewVolumesChecker extends ChangeNotifier {
  NewVolumesChecker._();

  static final instance = NewVolumesChecker._();

  static const _key = 'new_volumes';

  // NDL Search can take long for each series: the ones checked longest
  // ago are checked first, the others the next time
  static const maxSeries = 30;

  // a series checked within this isn't checked again before the others
  static const recheckAfter = Duration(days: 7);

  // NDL Search often answers 429 to the first request of a search while
  // it gets ready; nobody waits on a check, so it's asked more patiently
  // than a search typed in
  @visibleForTesting
  NDLSearchService Function() service = () => NDLSearchService(
        backoff: const [
          Duration(seconds: 5),
          Duration(seconds: 15),
          Duration(seconds: 30),
          Duration(seconds: 60),
          Duration(seconds: 90),
        ],
      );

  // series that couldn't be checked one after another: NDL Search can't
  // be reached (offline), the others would fail too
  static const _failuresToStop = 2;

  @visibleForTesting
  DateTime Function() clock = DateTime.now;

  bool checking = false;
  int done = 0;
  int total = 0;

  /// Series that couldn't be checked in the last check, left for the next
  int failed = 0;

  /// Whether the last check stopped as NDL Search couldn't be reached
  bool stopped = false;

  /// When a check last went through some series, null before the first
  DateTime? lastChecked;

  final found = <FoundVolume>[];
  final _checkedAt = <String, DateTime>{};
  // when a series couldn't be checked: it waits behind the others, so one
  // that always fails doesn't hold them back
  final _triedAt = <String, DateTime>{};
  final _hidden = <String>{};

  Future<void>? _loading;
  Future<void> _saving = Future.value();

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_key);
      if (text == null) return;
      final json = jsonDecode(text);
      if (json is! Map) return;
      lastChecked = _date(json['last']);
      // each part on its own: one that can't be read doesn't lose the rest
      _readTimes(json['checked'], _checkedAt);
      _readTimes(json['tried'], _triedAt);
      final list = json['found'];
      if (list is List) {
        found
          ..clear()
          ..addAll(list.map(FoundVolume.fromJSON).whereType<FoundVolume>());
      }
      final hidden = json['hidden'];
      if (hidden is List) _hidden.addAll(hidden.whereType<String>());
    } catch (e) {
      // what can't be read is found again by the next check
      debugPrint('the new volumes found were not read: $e');
    } finally {
      notifyListeners();
    }
  }

  static DateTime? _date(Object? value) {
    if (value is! int) return null;
    try {
      return DateTime.fromMillisecondsSinceEpoch(value);
    } catch (_) {
      return null;
    }
  }

  static void _readTimes(Object? json, Map<String, DateTime> into) {
    if (json is! Map) return;
    json.forEach((key, value) {
      final at = _date(value);
      if (key is String && at != null) into[key] = at;
    });
  }

  // written in turn, so an older state isn't saved last
  Future<void> _save() {
    final text = jsonEncode({
      if (lastChecked != null) 'last': lastChecked!.millisecondsSinceEpoch,
      'checked': {
        for (final e in _checkedAt.entries)
          e.key: e.value.millisecondsSinceEpoch,
      },
      'tried': {
        for (final e in _triedAt.entries) e.key: e.value.millisecondsSinceEpoch,
      },
      'found': [for (final volume in found) volume.toJSON()],
      'hidden': _hidden.toList(),
    });
    return _saving = _saving.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_key, text);
      } catch (e) {
        debugPrint('the new volumes found were not saved: $e');
      }
    });
  }

  bool _due(SeriesToCheck series, DateTime now) {
    final checked = _checkedAt[series.key];
    return checked == null || now.difference(checked) >= recheckAfter;
  }

  // when the series was last asked for, checked or not
  DateTime? _askedAt(SeriesToCheck series) {
    final checked = _checkedAt[series.key];
    final tried = _triedAt[series.key];
    if (checked == null || tried == null) return checked ?? tried;
    return checked.isAfter(tried) ? checked : tried;
  }

  /// The series to check now: the ones due (never checked, or not for
  /// [recheckAfter]), those never asked for first, then the ones asked for
  /// longest ago, then the most recently added. All of them in that order
  /// when none is due, as the check was asked for.
  @visibleForTesting
  List<SeriesToCheck> order(List<SeriesToCheck> series) {
    final now = clock();
    final due = series.where((e) => _due(e, now)).toList();
    final indexed = (due.isEmpty ? series : due).asMap().entries.toList();
    indexed.sort((a, b) {
      final atA = _askedAt(a.value), atB = _askedAt(b.value);
      if (atA != atB) {
        if (atA == null) return -1;
        if (atB == null) return 1;
        final at = atA.compareTo(atB);
        if (at != 0) return at;
      }
      return a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  Future<void> check(Future<List<Book>> library) async {
    if (checking) return;
    checking = true;
    failed = 0;
    stopped = false;
    done = 0;
    total = 0;
    notifyListeners();

    try {
      await load();
      final books = await library;
      final all = seriesToCheck(books);
      final series = order(all).take(maxSeries).toList();
      total = series.length;
      notifyListeners();

      // what's kept of series no longer to check (finished, removed,
      // renamed) is let go
      final keys = all.map((e) => e.key).toSet();
      found.removeWhere((e) => !keys.contains(e.seriesKey));
      _checkedAt.removeWhere((key, _) => !keys.contains(key));
      _triedAt.removeWhere((key, _) => !keys.contains(key));
      _hidden.removeWhere((id) {
        final at = id.lastIndexOf('\u0000');
        return at >= 0 && !keys.contains(id.substring(0, at));
      });

      // a volume in the library under another title isn't the next one
      final isbns = _isbns(books);
      final ndl = service();
      var failures = 0;
      for (final item in series) {
        final results = await ndl.searchSince(
          title: item.title,
          creator: item.author,
          from: item.from,
        );
        if (results == null) {
          failed++;
          _triedAt[item.key] = clock();
          await _save();
          if (++failures >= _failuresToStop) {
            stopped = true;
            break;
          }
          notifyListeners();
          continue;
        }
        failures = 0;

        final next = findNextVolumeNumbered(
          item,
          results,
          skip: (result, volume) =>
              isbns.contains(result.isbn) ||
              FoundVolume.of(item, volume, result).ids.any(_hidden.contains),
        );
        found.removeWhere((e) => e.seriesKey == item.key);
        if (next != null) found.add(FoundVolume.of(item, next.key, next.value));
        _checkedAt[item.key] = clock();
        _triedAt.remove(item.key);
        lastChecked = clock();
        done++;
        notifyListeners();
        await _save();
      }
    } finally {
      checking = false;
      notifyListeners();
      await _save();
    }
  }

  static Set<String> _isbns(List<Book> library) => {
        for (final book in library)
          if (book.isbn != null) normalizeISBN(book.isbn!) ?? book.isbn!,
      };

  /// The volumes found that are still not in [library]
  List<FoundVolume> visible(List<Book> library) {
    if (found.isEmpty) return const [];
    final series = {for (final s in seriesToCheck(library)) s.key: s};
    final isbns = _isbns(library);
    return found.where((e) {
      final s = series[e.seriesKey];
      return s != null &&
          e.volume > s.latestVolume &&
          !s.volumesInLibrary.contains(e.volume) &&
          !isbns.contains(e.isbn);
    }).toList();
  }

  /// The series of [library] that weren't checked, or not for
  /// [recheckAfter]: what the next check looks for
  int due(List<Book> library) {
    final now = clock();
    return seriesToCheck(library).where((e) => _due(e, now)).length;
  }

  /// Not shown again, e.g. a book that isn't the next volume; the series
  /// is checked again first, for the volume after it. [hidden] false
  /// shows it again.
  Future<void> hide(FoundVolume volume, {bool hidden = true}) async {
    if (hidden) {
      _hidden.addAll(volume.ids);
      found.removeWhere(volume.isSameAs);
      _checkedAt.remove(volume.seriesKey);
    } else {
      _hidden.removeAll(volume.ids);
      // the one found after it was hidden is the volume after it
      found
        ..removeWhere((e) => e.seriesKey == volume.seriesKey)
        ..add(volume);
    }
    notifyListeners();
    await _save();
  }

  /// How many volumes are hidden
  int get hiddenCount => _hidden.where((id) => id.contains('\u0000')).length;

  /// Every hidden volume shown again, found by the next check
  Future<void> showHidden() async {
    for (final id in _hidden) {
      final at = id.lastIndexOf('\u0000');
      if (at >= 0) _checkedAt.remove(id.substring(0, at));
    }
    _hidden.clear();
    notifyListeners();
    await _save();
  }

  @visibleForTesting
  void reset() {
    checking = false;
    failed = 0;
    stopped = false;
    done = 0;
    total = 0;
    lastChecked = null;
    found.clear();
    _checkedAt.clear();
    _triedAt.clear();
    _hidden.clear();
    _loading = null;
    _saving = Future.value();
  }
}
