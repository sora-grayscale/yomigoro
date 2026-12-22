/// Text as typed in Japanese, made comparable: titles that differ only in
/// katakana and hiragana, full and half width, ASCII case, spaces or
/// middle dots are the same. Only ASCII is lowercased, so that it folds as
/// Fold in core/diary (Go) does, rune for rune.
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
    // 〜 as ～, which turns to ~
    if (c == 0x301C) c = 0x7E;
    // combining voicing marks as the half width ones
    if (c == 0x3099) c = 0xFF9E;
    if (c == 0x309A) c = 0xFF9F;
    // full width ASCII to half width
    if (c >= 0xFF01 && c <= 0xFF5E) c -= 0xFEE0;
    // half width katakana to full width, voicing marks joined
    if (c >= 0xFF66 && c <= 0xFF9D) {
      c = _halfKana.codeUnitAt(c - 0xFF66);
    } else if ((c == 0xFF9E || c == 0xFF9F) && out.isNotEmpty) {
      final text = out.toString();
      final last = text.codeUnitAt(text.length - 1);
      final voiced = _voice(last, c == 0xFF9F);
      if (voiced != null) {
        out
          ..clear()
          ..write(text.substring(0, text.length - 1))
          ..writeCharCode(voiced);
        continue;
      }
    }
    // katakana to hiragana, ヴ included
    if (c >= 0x30A1 && c <= 0x30F6) c -= 0x60;
    if (c >= 0x41 && c <= 0x5A) c += 0x20;
    out.writeCharCode(c);
  }
  return out.toString();
}

// ｦ to ﾝ as full width katakana, turned to hiragana after
const _halfKana = 'ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテト'
    'ナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン';

/// The kana with a voicing mark (゛) or, if [semi], a half one (゜)
int? _voice(int kana, bool semi) {
  // hiragana, as katakana was turned already
  if (!semi && kana == 0x3046) return 0x3094; // う゛ ゔ
  // か to ち, then つ, て and と
  final isKa = (kana >= 0x304B && kana <= 0x3062 && kana.isOdd) ||
      (kana >= 0x3064 && kana <= 0x3069 && kana.isEven);
  final isHa = kana >= 0x306F && kana <= 0x307B && (kana - 0x306F) % 3 == 0;
  if (!semi && (isKa || isHa)) return kana + 1;
  if (semi && isHa) return kana + 2;
  return null;
}

/// [word] in katakana when it is written in hiragana only (ー too), else
/// null
String? diaryKatakana(String word) {
  var any = false;
  final out = StringBuffer();
  for (final c in word.runes) {
    final hiragana = c >= 0x3041 && c <= 0x3096;
    if (!hiragana && c != 0x30FC) return null;
    any = any || hiragana;
    out.writeCharCode(hiragana ? c + 0x60 : c);
  }
  return any ? out.toString() : null;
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
