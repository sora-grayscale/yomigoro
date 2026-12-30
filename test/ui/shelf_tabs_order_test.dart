import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/ui/settings_screen/set_book_lists_order_screen.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  testWidgets('a tab is moved by its handle at once', (tester) async {
    final tabs = BookListsOrderCubit();
    addTearDown(tabs.close);
    await pumpAt(
      tester,
      BlocProvider.value(value: tabs, child: const SetBookListsOrderScreen()),
      width: 360,
      scale: 1,
    );
    final before = [...tabs.state.order];
    final finger = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle_rounded).first));
    for (var i = 0; i < 9; i++) {
      await finger.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(tabs.state.order.first, isNot(before.first));
    expect(tabs.state.order.toSet(), before.toSet());
  });
}
