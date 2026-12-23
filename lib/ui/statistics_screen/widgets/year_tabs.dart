import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// A tab for all years and one for each of [years]. The year chosen stays
/// so when another comes or goes.
class YearTabs extends StatefulWidget {
  const YearTabs({super.key, required this.years, required this.pageOf});

  final List<int> years;

  /// The page of a year, null for all
  final Widget Function(int? year) pageOf;

  @override
  State<YearTabs> createState() => _YearTabsState();
}

class _YearTabsState extends State<YearTabs> with TickerProviderStateMixin {
  late TabController _tabs = _controller(0);

  TabController _controller(int index) => TabController(
      length: widget.years.length + 1, initialIndex: index, vsync: this);

  @override
  void didUpdateWidget(YearTabs old) {
    super.didUpdateWidget(old);
    if (listEquals(old.years, widget.years)) return;
    final before = _tabs;
    final chosen = before.index == 0 ? null : old.years[before.index - 1];
    // all of them when it's gone
    _tabs = _controller(chosen == null ? 0 : widget.years.indexOf(chosen) + 1);
    // the bar and the pages still listen to it until they're built
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // all alone there is nothing to choose
          if (widget.years.isNotEmpty)
            TabBar(
              controller: _tabs,
              tabAlignment: TabAlignment.start,
              isScrollable: true,
              tabs: [
                Tab(child: Text(LocaleKeys.all_years.tr())),
                for (final year in widget.years) Tab(child: Text('$year')),
              ],
            ),
          Expanded(
            child: TabBarView(
              // not another year's page under the tab
              key: ObjectKey(_tabs),
              controller: _tabs,
              children: [
                for (final year in [null, ...widget.years]) widget.pageOf(year),
              ],
            ),
          ),
        ],
      );
}
