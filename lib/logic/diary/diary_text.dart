/// Text as typed in Japanese, made comparable: titles that differ only in
/// katakana and hiragana, full and half width letters and digits, case,
/// spaces or middle dots are the same.
String diaryFold(Object? text) {
  if (text is! String) return '';
  final out = StringBuffer();
  for (final rune in text.runes) {
    var c = rune;
    // spaces and middle dots: 「千と千尋 の」「ドクター・ストレンジラブ」
    if (c == 0x20 ||
        c == 0x3000 ||
        c == 0x09 ||
        c == 0x0A ||
        c == 0x30FB ||
        c == 0xFF65 ||
        c == 0x00B7) {
      continue;
    }
    // full width ASCII to half width
    if (c >= 0xFF01 && c <= 0xFF5E) c -= 0xFEE0;
    // katakana to hiragana, ヴ included
    if (c >= 0x30A1 && c <= 0x30F6) c -= 0x60;
    out.writeCharCode(c);
  }
  return out.toString().toLowerCase();
}

/// Full width digits, as a Japanese keyboard may type them, to ASCII
String diaryDigits(String text) {
  final out = StringBuffer();
  for (final c in text.runes) {
    out.writeCharCode(c >= 0xFF10 && c <= 0xFF19 ? c - 0xFEE0 : c);
  }
  return out.toString();
}

/// The year typed, null when there's none, or [invalidDiaryYear] when it
/// isn't one of 1 to 9999
int? diaryYear(String typed) {
  final text = diaryDigits(typed).trim();
  if (text.isEmpty) return null;
  final year = int.tryParse(text);
  if (year == null || year < 1 || year > 9999) return invalidDiaryYear;
  return year;
}

const invalidDiaryYear = -1;
