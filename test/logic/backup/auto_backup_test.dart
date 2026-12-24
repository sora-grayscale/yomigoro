import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/backup/auto_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Folder extends BackupFolder {
  final files = <String>['of another phone.backup'];
  bool gone = false;
  bool locked = false;

  @override
  Future<MapEntry<String, String>?> pick() async =>
      const MapEntry('content://books', '本の記録');

  @override
  Future<BackupFile> write(String folder, String name, Uint8List bytes) async {
    if (gone) throw StateError('gone');
    files.add(name);
    return BackupFile(name, bytes.length);
  }

  @override
  Future<void> delete(BackupFile file) async {
    if (locked) throw StateError('locked');
    files.remove(file.uri);
  }
}

void main() {
  late _Folder folder;
  final bytes = Uint8List(3);
  // other records each time
  var records = 0;
  Future<EncodedBackup?> read() async => EncodedBackup(bytes, '${records++}');
  DateTime day(int day, [int hour = 21]) => DateTime(2026, 12, day, hour);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AutoBackup.reset();
    AutoBackup.place = folder = _Folder();
  });

  test('nothing is written before a folder is chosen', () async {
    await AutoBackup.run(read, now: day(1));
    expect(folder.files, hasLength(1));
  });

  test('one a day, of the days something was recorded', () async {
    await AutoBackup.choose();
    await AutoBackup.run(read, now: day(1));
    expect(folder.files.last, 'Yomigoro-2026-12-01-2100.backup');
    await AutoBackup.changed();
    await AutoBackup.run(read, now: day(1, 23));
    expect(folder.files, hasLength(2));
    await AutoBackup.run(read, now: day(2));
    expect(folder.files, hasLength(3));
    // nothing recorded since
    await AutoBackup.run(read, now: day(3));
    expect(folder.files, hasLength(3));
  });

  test('the newest seven are kept, and what others wrote', () async {
    await AutoBackup.choose();
    for (var i = 1; i <= 10; i++) {
      await AutoBackup.changed();
      await AutoBackup.run(read, now: day(i));
    }
    expect(folder.files, hasLength(1 + AutoBackup.kept));
    expect(folder.files.first, 'of another phone.backup');
    expect(folder.files[1], startsWith('Yomigoro-2026-12-04'));
  });

  test('an empty shelf takes the place of nothing', () async {
    await AutoBackup.choose();
    await AutoBackup.run(() async => null, now: day(1));
    expect(folder.files, hasLength(1));
    expect(AutoBackup.state.value.failed, isFalse);
    expect(AutoBackup.state.value.last, isNull);
  });

  test('a folder that is gone is told of, and tried again', () async {
    await AutoBackup.choose();
    await AutoBackup.run(read, now: day(1));
    await AutoBackup.changed();
    folder.gone = true;
    await AutoBackup.run(read, now: day(2));
    expect(AutoBackup.state.value.failed, isTrue);
    expect(AutoBackup.state.value.last, day(1));
    // also after a start
    AutoBackup.reset();
    await AutoBackup.load();
    expect(AutoBackup.state.value.failed, isTrue);
    folder.gone = false;
    await AutoBackup.run(read, now: day(2, 22));
    expect(AutoBackup.state.value.failed, isFalse);
    expect(folder.files, hasLength(3));
  });

  test('recorded while it is made, there is one the next day too', () async {
    await AutoBackup.choose();
    final reading = Completer<EncodedBackup?>();
    final running = AutoBackup.run(() => reading.future, now: day(1));
    await pumpEventQueue();
    await AutoBackup.changed();
    reading.complete(EncodedBackup(bytes, 'x'));
    await running;
    expect(AutoBackup.state.value.changed, isTrue);
    await AutoBackup.run(read, now: day(2));
    expect(folder.files, hasLength(3));
  });

  test('turned off, those there are stay and the time is known', () async {
    await AutoBackup.choose();
    await AutoBackup.run(read, now: day(1));
    await AutoBackup.turnOff();
    await AutoBackup.changed();
    await AutoBackup.run(read, now: day(2));
    expect(folder.files, hasLength(2));
    expect(AutoBackup.state.value.newest, day(1));
  });

  test('the same records again push nothing out', () async {
    Future<EncodedBackup?> same() async => EncodedBackup(bytes, 'same');
    await AutoBackup.choose();
    for (var i = 1; i <= 3; i++) {
      await AutoBackup.changed();
      await AutoBackup.run(same, now: day(i));
    }
    expect(folder.files, hasLength(2));
    expect(AutoBackup.state.value.last, day(1));
  });

  test('what could not be deleted is tried again', () async {
    await AutoBackup.choose();
    folder.locked = true;
    for (var i = 1; i <= 9; i++) {
      await AutoBackup.changed();
      await AutoBackup.run(read, now: day(i));
    }
    expect(folder.files, hasLength(10));
    folder.locked = false;
    await AutoBackup.changed();
    await AutoBackup.run(read, now: day(10));
    expect(folder.files, hasLength(1 + AutoBackup.kept));
  });

  test('the same folder chosen again makes no other one that day', () async {
    await AutoBackup.choose();
    await AutoBackup.run(read, now: day(1));
    await AutoBackup.choose();
    await AutoBackup.changed();
    await AutoBackup.run(read, now: day(1, 22));
    expect(folder.files, hasLength(2));
  });

  test('turned off while it is made, nothing is written', () async {
    await AutoBackup.choose();
    final reading = Completer<EncodedBackup?>();
    final running = AutoBackup.run(() => reading.future, now: day(1));
    await pumpEventQueue();
    await AutoBackup.turnOff();
    reading.complete(EncodedBackup(bytes, 'x'));
    await running;
    expect(folder.files, hasLength(1));
    expect(AutoBackup.state.value.on, isFalse);
  });
}
