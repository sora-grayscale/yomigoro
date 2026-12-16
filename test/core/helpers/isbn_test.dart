import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/helpers/isbn.dart';

void main() {
  test('ISBN matches shared edition examples', () {
    final examples =
        jsonDecode(File('core/testdata/isbn.json').readAsStringSync()) as List;
    for (final pair in examples.cast<List>()) {
      final raw = pair.first as String;
      expect(isISBN(raw) ? normalizeISBN(raw) : '', pair.last, reason: raw);
    }
  });
}
