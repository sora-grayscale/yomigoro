import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/resources/ndl_search_service.dart';
import 'package:openreads/ui/search_ol_screen/widgets/widgets.dart';

import 'harness.dart';

Widget _waiting(NDLSearchStatus status, {VoidCallback? onCancel}) => Center(
      child: NDLSearchWaiting(status: status, onCancel: onCancel ?? () {}),
    );

void main() {
  setUpAll(setUpUi);

  testWidgets('quiet for the first seconds, then says why it is slow',
      (tester) async {
    var cancelled = false;
    await pumpAt(
        tester,
        _waiting(const NDLSearchStatus.searching(),
            onCancel: () => cancelled = true),
        width: 412,
        scale: 1.0);
    expect(find.textContaining('国立国会図書館サーチ'), findsNothing);

    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('国立国会図書館サーチ'), findsOneWidget);
    await tester.tap(find.text('キャンセル'));
    expect(cancelled, isTrue);
  });

  testWidgets('counts down while NDL Search is busy', (tester) async {
    var cancelled = false;
    await pumpAt(
      tester,
      _waiting(
        const NDLSearchStatus.waiting(
          retryIn: Duration(seconds: 15),
          attempt: 2,
        ),
        onCancel: () => cancelled = true,
      ),
      width: 412,
      scale: 1.0,
    );
    expect(find.textContaining('15秒後'), findsOneWidget);
    expect(find.textContaining('（2/3）'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('10秒後'), findsOneWidget);

    await tester.tap(find.text('キャンセル'));
    expect(cancelled, isTrue);
  });

  forEachSize('fits', (tester, width, scale) async {
    await pumpAt(
      tester,
      _waiting(const NDLSearchStatus.waiting(
        retryIn: Duration(seconds: 30),
        attempt: 3,
      )),
      width: width,
      scale: scale,
    );
    await tester.pump(const Duration(seconds: 4));
  });
}
