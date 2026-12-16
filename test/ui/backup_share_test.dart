import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/backup/backup_export.dart';
import 'package:share_plus/share_plus.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpUi);
  testWidgets(
      'sharing passes the backup path and popover anchor and waits for dismissal',
      (tester) async {
    await pumpAt(tester, const Center(child: Text('保存')), width: 768, scale: 1);
    final tile = find.text('保存');
    final result = Completer<ShareResult>();
    var completed = false;
    ShareParams? received;
    final sharing = BackupExport.shareBackup(tester.element(tile),
        prepare: (_) async => '/tmp/books.backup',
        share: (params) {
          received = params;
          return result.future;
        }).then((_) => completed = true);
    await tester.pump();
    expect(received!.files!.single.path, '/tmp/books.backup');
    expect(received!.sharePositionOrigin, tester.getRect(tile));
    expect(completed, isFalse);
    result.complete(const ShareResult('', ShareResultStatus.dismissed));
    await sharing;
    expect(completed, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });
  testWidgets('no share sheet after failed preparation or leaving the screen',
      (tester) async {
    await pumpAt(tester, const Text('保存'), width: 320, scale: 1);
    final context = tester.element(find.text('保存'));
    Future<ShareResult> unexpected(ShareParams params) async =>
        fail('unexpected share');
    await BackupExport.shareBackup(context,
        prepare: (_) async => null, share: unexpected);
    final path = Completer<String?>();
    final sharing = BackupExport.shareBackup(context,
        prepare: (_) => path.future, share: unexpected);
    await tester.pumpWidget(const SizedBox());
    path.complete('/tmp/books.backup');
    await sharing;
  });
}
