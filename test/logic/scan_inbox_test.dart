import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<String> _isbns() => ScanInbox.entries.value.map((e) => e.isbn).toList();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ScanInbox.resetForTesting();
  });

  test('keeps books once, the last one scanned first', () async {
    expect(await ScanInbox.add(['9784101010014', '9784062748681']), 2);
    expect(await ScanInbox.add(['9784062748681', '9784167158057']), 1);
    expect(_isbns(), ['9784167158057', '9784062748681', '9784101010014']);
  });

  test('takes added books off the list', () async {
    await ScanInbox.add(['9784101010014', '9784062748681']);
    await ScanInbox.remove(['9784101010014', '9780000000000']);
    expect(_isbns(), ['9784062748681']);
  });

  test('is kept when the app is opened again', () async {
    await ScanInbox.add(['9784101010014'], now: DateTime(2026, 12, 14, 18));
    ScanInbox.resetForTesting();
    await ScanInbox.load();
    expect(_isbns(), ['9784101010014']);
    expect(
        ScanInbox.entries.value.single.scannedAt, DateTime(2026, 12, 14, 18));
  });

  test('remembers books scanned to be wanted', () async {
    await ScanInbox.add(['9784101010014'], wanted: true);
    await ScanInbox.add(['9784062748681']);
    ScanInbox.resetForTesting();
    await ScanInbox.load();
    expect(
      {for (final e in ScanInbox.entries.value) e.isbn: e.wanted},
      {'9784062748681': false, '9784101010014': true},
    );
  });

  test('a book taken off is put back where it was', () async {
    await ScanInbox.add(['9784101010014', '9784062748681', '9784167158057']);
    final entry = ScanInbox.entries.value[1];
    await ScanInbox.remove([entry.isbn]);
    await ScanInbox.restore(entry, 1);
    await ScanInbox.restore(entry, 0);
    expect(_isbns(), ['9784167158057', '9784062748681', '9784101010014']);
  });

  test('wanted or not can be chosen later, and is kept', () async {
    await ScanInbox.add(['9784101010014', '9784062748681']);
    await ScanInbox.setWanted(['9784101010014'], true);
    ScanInbox.resetForTesting();
    await ScanInbox.load();
    expect(ScanInbox.entries.value.map((e) => e.wanted), [false, true]);
  });

  test('a list that can not be read is started again', () async {
    SharedPreferences.setMockInitialValues({
      'scan_inbox': '[{"isbn": "9784101010014", "at": 1}, {"isbn": 3}, "x"',
    });
    await ScanInbox.load();
    expect(_isbns(), isEmpty);

    SharedPreferences.setMockInitialValues({
      'scan_inbox': '[{"isbn": "9784101010014", "at": 1}, {"isbn": 3}, "x"]',
    });
    ScanInbox.resetForTesting();
    await ScanInbox.load();
    expect(_isbns(), ['9784101010014']);
  });
}
