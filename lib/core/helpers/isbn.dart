/// Removes spaces and hyphens and converts full-width characters typed with
/// a Japanese keyboard, e.g. "９７８－４" to "9784".
String _isbnCharacters(String text) {
  final ascii = String.fromCharCodes(text.runes.map((rune) {
    // full-width digits and letters (０-９, Ａ-Ｚ, ａ-ｚ)
    if (rune >= 0xFF10 && rune <= 0xFF19 ||
        rune >= 0xFF21 && rune <= 0xFF3A ||
        rune >= 0xFF41 && rune <= 0xFF5A) {
      return rune - 0xFEE0;
    }
    return rune;
  }));

  // hyphens, dashes, the long vowel mark and the full-width space
  return ascii
      .replaceAll(RegExp('[\\s\\-\u2010-\u2015\u2212\u30FC\uFF0D\u3000]'), '')
      .toUpperCase();
}

/// Returns the ISBN-13 form of an ISBN-10 or ISBN-13 (hyphens are ignored),
/// or null if it isn't one.
String? normalizeISBN(String isbn) {
  final digits = _isbnCharacters(isbn);

  if (RegExp(r'^\d{13}$').hasMatch(digits)) return digits;
  if (!RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) return null;

  final isbn13 = '978${digits.substring(0, 9)}';
  var sum = 0;
  for (var i = 0; i < isbn13.length; i++) {
    sum += int.parse(isbn13[i]) * (i.isEven ? 1 : 3);
  }

  return '$isbn13${(10 - sum % 10) % 10}';
}

/// Whether the text is an ISBN-10 or ISBN-13 with a valid check digit
/// (hyphens and spaces are ignored).
bool isISBN(String text) {
  final digits = _isbnCharacters(text);

  if (RegExp(r'^97[89]\d{10}$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
    }
    return sum % 10 == 0;
  }

  if (RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += (digits[i] == 'X' ? 10 : int.parse(digits[i])) * (10 - i);
    }
    return sum % 11 == 0;
  }

  return false;
}
