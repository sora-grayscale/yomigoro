import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/backup/restore_progress.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);

  for (final fails in [false, true]) {
    testWidgets(
        'a restore can\'t be left till it\'s over, ${fails ? 'failed' : 'done'}',
        (tester) async {
      final restore = Completer<void>();
      Object? error;
      await pumpAt(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => whileRestoring<void>(context, (tell) {
              tell('3/10');
              return restore.future;
            }).catchError((Object e) {
              error = e;
            }),
            child: const Text('restore'),
          ),
        ),
        width: 320,
        scale: 2,
      );
      await tester.tap(find.text('restore'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final message = find.textContaining('3/10');
      expect(message, findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(message, findsOneWidget);

      fails ? restore.completeError('broken') : restore.complete();
      await tester.pumpAndSettle();
      expect(message, findsNothing);
      expect(error, fails ? 'broken' : null);
      expect(tester.takeException(), isNull);
    });
  }
}
