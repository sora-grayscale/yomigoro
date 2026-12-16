import 'dart:convert';

/// Version 5 stores consecutive JSON objects, not a JSON array. Escape
/// separators inside fields so older readers can still split our backups.
String encodeBookRecord(Map<String, dynamic> book) => jsonEncode(book)
    .replaceAll('@@@@@', r'\u0040\u0040\u0040\u0040\u0040')
    .replaceAll('}|||||{', r'}\u007c||||{');

/// Read old exports too, including literal separators in notes and the
/// early Openreads delimiter between objects. Tags also contain |||||.
List<String> splitBookRecords(String data) {
  final records = <String>[];
  var start = 0;
  var quoted = false;
  for (var i = 0; i < data.length; i++) {
    final char = data.codeUnitAt(i);
    if (quoted && char == 0x5c) {
      i++; // escaped character
    } else if (char == 0x22) {
      quoted = !quoted;
    } else if (!quoted &&
        ((char == 0x40 && data.startsWith('@@@@@', i)) ||
            (char == 0x7c && i > 0 && data.startsWith('}|||||{', i - 1)))) {
      records.add(data.substring(start, i));
      start = i + 5;
      i = start - 1;
    }
  }
  // A truncated string makes the remaining boundaries ambiguous. Do not
  // replace the current library with just the records before it.
  if (quoted) throw const FormatException('Unterminated backup field');
  records.add(data.substring(start));
  return records;
}
