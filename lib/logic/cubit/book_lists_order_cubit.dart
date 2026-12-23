import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';

/// The tabs of the shelf in their order, and those not there
class ShelfTabs {
  const ShelfTabs({
    this.order = ShelfTab.values,
    this.hidden = const {ShelfTab.unfinished},
    this.visited,
  });

  final List<ShelfTab> order;
  final Set<ShelfTab> hidden;

  /// A hidden one gone to from the menu: it's there until the app is closed
  final ShelfTab? visited;

  List<ShelfTab> get shown => [
        for (final tab in order)
          if (!hidden.contains(tab) || tab == visited) tab,
      ];

  /// [tab], or the first when it isn't there
  ShelfTab at(ShelfTab tab) => shown.contains(tab) ? tab : shown.first;
}

class BookListsOrderCubit extends HydratedCubit<ShelfTabs> {
  BookListsOrderCubit() : super(const ShelfTabs());

  void updateOrder(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }

    final order = [...state.order];
    order.insert(newIndex, order.removeAt(oldIndex));
    emit(ShelfTabs(order: order, hidden: state.hidden, visited: state.visited));
  }

  /// Puts a tab on the shelf or takes it away, but never the last one
  void setShown(ShelfTab tab, bool shown) {
    final hidden = {...state.hidden};
    shown ? hidden.remove(tab) : hidden.add(tab);
    if (hidden.length == state.order.length) return;
    emit(ShelfTabs(order: state.order, hidden: hidden));
  }

  void visit(ShelfTab tab) =>
      emit(ShelfTabs(order: state.order, hidden: state.hidden, visited: tab));

  @override
  ShelfTabs fromJson(Map<String, dynamic> json) {
    List<ShelfTab> tabs(Object? names) => [
          for (final name in names is List ? names : const [])
            for (final tab in ShelfTab.values)
              if (tab.name == name) tab,
        ];

    final order = tabs(json['book_lists_order']).toSet().toList();
    // of before ほしい was a tab: it goes after 積読. 中断 goes, unless it
    // was moved to where it's used.
    final old = !order.contains(ShelfTab.wanted);
    final hidden = old
        ? {
            if (order.isEmpty || order.last == ShelfTab.unfinished)
              ShelfTab.unfinished
          }
        : tabs(json['hidden_lists']).toSet();
    if (old) {
      order.insert(order.indexOf(ShelfTab.forLater) + 1, ShelfTab.wanted);
    }
    for (final tab in ShelfTab.values) {
      if (!order.contains(tab)) order.add(tab);
    }
    if (hidden.length == order.length) hidden.remove(order.first);
    return ShelfTabs(order: order, hidden: hidden);
  }

  @override
  Map<String, dynamic>? toJson(ShelfTabs state) => {
        'book_lists_order': [for (final tab in state.order) tab.name],
        'hidden_lists': [for (final tab in state.hidden) tab.name],
      };
}
