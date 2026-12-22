import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_wikidata.dart';

// the same cases as core/diary in Go
final _cases =
    jsonDecode(File('core/testdata/wikidata.json').readAsStringSync())
        as Map<String, dynamic>;

final _items = (_cases['items'] as Map).cast<String, Object?>();
final _names = (_cases['names'] as Map).cast<String, Object?>();

DiaryRow _item(Object? id) => (_items[id] as Map).cast<String, Object?>();

void main() {
  test('the shared cases are there', () {
    expect(_cases['rank'], isNotEmpty);
    expect(_cases['works'], isNotEmpty);
    expect(_cases['names_of'], isNotEmpty);
  });

  group('rankWikidata', () {
    for (final c in _cases['rank'] as List) {
      test(c['name'], () {
        final items = [for (final id in c['found'] as List) _item(id)];
        final hints = (c['hints'] as List? ?? const []).cast<String>();
        expect(rankWikidata(c['typed'] as String, items, hints),
            c['expect'] ?? []);
      });
    }
  });

  group('wikipediaHints', () {
    for (final c in _cases['hints'] as List) {
      test(c['name'], () {
        final pages = [
          for (final page in c['pages'] as List)
            DiaryWikiPage(
                page['title'] as String, (page['from'] as List).cast<String>()),
        ];
        expect(wikipediaHints(c['typed'] as String, pages), c['expect']);
      });
    }
  });

  group('workFromWikidata', () {
    for (final c in _cases['works'] as List) {
      test(c['name'], () {
        final work = workFromWikidata(_item(c['item']), _names, c['typed']);
        expect(work, c['expect']);
      });
    }
  });

  group('wikidataNames', () {
    for (final c in _cases['names_of'] as List) {
      test(c['name'], () {
        expect(wikidataNames(_item(c['item'])), c['expect']);
      });
    }
  });

  test('the classes looked for, and their kinds', () {
    expect(wikidataKinds, _cases['kinds']);
  });
}
