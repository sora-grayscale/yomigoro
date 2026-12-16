import 'package:openreads/core/helpers/series_parser.dart';

/// Indices refer to the frozen search results, even after sorting by volume.
class SearchSelection {
  SearchSelection(this.series) {
    final bySeries = <Object, List<int>>{};
    for (var i = 0; i < series.length; i++) {
      final Object key = series[i].seriesKey ?? i;
      (bySeries[key] ??= <int>[]).add(i);
    }
    for (final group in bySeries.values) {
      if (group.length > 1) {
        group.sort((a, b) {
          final byVolume = series[a].volume!.compareTo(series[b].volume!);
          return byVolume != 0 ? byVolume : a.compareTo(b);
        });
        groups[group.first] = group;
      }
      order.addAll(group);
    }
  }

  final List<SeriesInfo> series;
  final order = <int>[];
  final groups = <int, List<int>>{};
  final selected = <int>{};

  void toggleGroup(List<int> group) {
    if (selected.containsAll(group)) {
      selected.removeAll(group);
    } else {
      selected.addAll(group);
    }
  }

  // Do not guess which edition to choose when a volume occurs twice.
  bool canChooseThrough(List<int> group) =>
      group.length >= 3 &&
      group.every((i) => series[i].kind == VolumeKind.number) &&
      group.map((i) => series[i].volume).toSet().length == group.length;

  void chooseThrough(List<int> group, int last) {
    selected.removeAll(group);
    selected.addAll(group.take(last + 1));
  }
}
