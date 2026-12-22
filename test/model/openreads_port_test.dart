import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ol_edition_result.dart';

void main() {
  test('readings of only a reading time are read, and come last', () {
    final book = Book.fromJSON({
      'title': 't',
      'author': '',
      'status': 1,
      'readings':
          '||60000;2026-01-02T00:00:00.000||;||90000;2026-03-04T00:00:00.000||',
    });
    expect(
      book.readings.map((e) => e.startDate),
      [DateTime(2026, 3, 4), DateTime(2026, 1, 2), null, null],
    );
  });

  test('the formats of Open Library are free text', () {
    BookFormat? format(Object? text) =>
        OLEditionResult.fromJson({'physical_format': text}).physicalFormat;
    expect(format('paperback'), BookFormat.paperback);
    expect(format('Mass Market Paperback'), BookFormat.paperback);
    expect(format('Hardcover'), BookFormat.hardcover);
    expect(format('E-book'), BookFormat.ebook);
    expect(format('Audio CD'), BookFormat.audiobook);
    expect(format('Spiral-bound'), isNull);
    expect(format(null), isNull);
  });

  test('the language of an edition', () {
    final edition = OLEditionResult.fromJson({
      'languages': [
        {'key': '/languages/jpn'}
      ],
    });
    expect(edition.languageCode, 'jpn');
    expect(OLEditionResult.fromJson({}).languageCode, isNull);
  });
}
