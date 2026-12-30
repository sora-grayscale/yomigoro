import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';

class SetBookListsOrderScreen extends StatelessWidget {
  const SetBookListsOrderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget proxyDecorator(
      Widget child,
      int index,
      Animation<double> animation,
    ) {
      return Material(
        color: Colors.transparent,
        child: ScaleTransition(
          scale: animation.drive(
            Tween<double>(begin: 1, end: 1.05).chain(
              CurveTween(curve: Curves.decelerate),
            ),
          ),
          child: child,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          LocaleKeys.tabs_order.tr(),
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: Row(
        children: [
          Expanded(
            child: BlocBuilder<BookListsOrderCubit, ShelfTabs>(
                builder: (context, tabs) {
              return ReorderableListView(
                proxyDecorator: proxyDecorator,
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.symmetric(horizontal: 0),
                children: <Widget>[
                  for (var i = 0; i < tabs.order.length; i++)
                    _tile(context, tabs, i),
                ],
                onReorder: (int oldIndex, int newIndex) => context
                    .read<BookListsOrderCubit>()
                    .updateOrder(oldIndex, newIndex),
                onReorderStart: (_) {
                  HapticFeedback.heavyImpact();
                },
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, ShelfTabs tabs, int index) {
    final tab = tabs.order[index];
    return SwitchListTile(
      key: ValueKey(tab),
      // long pressed, as before; the handle moves it at once
      title: ReorderableDelayedDragStartListener(
        index: index,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(tab.title),
        ),
      ),
      secondary: ReorderableDragStartListener(
        index: index,
        child: const SizedBox.square(
          dimension: 48,
          child: Icon(Icons.drag_handle_rounded),
        ),
      ),
      value: !tabs.hidden.contains(tab),
      // one is always there
      onChanged: tabs.order.length - tabs.hidden.length == 1 &&
              !tabs.hidden.contains(tab)
          ? null
          : (shown) => context.read<BookListsOrderCubit>().setShown(tab, shown),
    );
  }
}
