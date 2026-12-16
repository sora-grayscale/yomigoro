import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/ui/home_screen/widgets/metadata_sheet.dart';
import 'harness.dart';

void main() {
  setUpAll(setUpUi);
  for (final field in [BulkEditOption.author, BulkEditOption.publisher]) {
    testWidgets('blank $field cannot be submitted', (tester) async {
      String? result;
      await pumpAt(
          tester,
          Builder(
              builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showModalBottomSheet<String>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => MetadataSheet(field: field, count: 4));
                  },
                  child: const Text('編集'))),
          width: 320,
          scale: 1.3);
      await tester.tap(find.text('編集'));
      await tester.pumpAndSettle();
      expect(find.text('選択中 4'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '　 ');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '　山田 ');
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(result, '山田');
    });
  }
}
