import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/ja/release_notes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every note can be told in the app', () async {
    final files = Directory('docs/releases').listSync();
    final notes = await ReleaseNotes.all();
    expect(notes, hasLength(files.length));
    for (final note in notes) {
      expect(note.summary, isNotEmpty, reason: note.name);
      expect(note.sections, isNotEmpty, reason: note.name);
      final said = [
        note.summary,
        for (final section in note.sections) ...section.lines
      ].join('\n');
      // neither marks of Markdown nor how to install it
      for (final mark in ['**', '`', '](']) {
        expect(said, isNot(contains(mark)), reason: note.name);
      }
    }
    expect(notes.first.number, greaterThan(notes.last.number));
  });

  test('new until seen, and not to who begins', () async {
    SharedPreferences.setMockInitialValues({});
    await ReleaseNotes.load();
    expect(ReleaseNotes.unseen.value, isTrue);
    expect(await ReleaseNotes.markSeen(), isNull);
    await ReleaseNotes.load();
    expect(ReleaseNotes.unseen.value, isFalse);

    SharedPreferences.setMockInitialValues({'release_notes_seen': 40});
    await ReleaseNotes.load();
    expect(ReleaseNotes.unseen.value, isTrue);
    expect(await ReleaseNotes.markSeen(), 40);
  });
}
