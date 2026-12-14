import 'dart:math';

// Comparing what the user typed with book titles: the same title can be
// written in full-width or half-width letters, in old or new kanji, with
// or without spaces and punctuation, or in kana.

// common old forms of kanji (旧字体 and variants) in names and old titles
const _oldKanji = '齋齊斉國櫻學會體澤邊邉髙﨑濱廣圓鐵實氣與寶黑廳靜讀變樂賣聲壽藝澁眞將當';
const _newKanji = '斎斎斎国桜学会体沢辺辺高崎浜広円鉄実気与宝黒庁静読変楽売声寿芸渋真将当';

final Map<int, int> _kanji = {
  for (var i = 0; i < _oldKanji.runes.length; i++)
    _oldKanji.runes.elementAt(i): _newKanji.runes.elementAt(i),
};

// half-width katakana U+FF66–FF9D in order
const _halfWidthKana = 'ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノ'
    'ハヒフヘホマミムメモヤユヨラリルレロワン';

// punctuation and symbols that differ between how a title is written and
// how it's typed, e.g. 「推し、燃ゆ」 and 「推し燃ゆ」
final _punctuation = RegExp(
  r'[\s・･、。，,.．:：;；!！?？「」『』()（）\[\]［］〈〉《》【】"＂'
  "'＇“”‘’\\-‐－–—―〜～~/／=＝]",
);

/// Full-width letters, digits and spaces to their usual forms, half-width
/// katakana to full-width, circled numbers to digits: the parts of Unicode
/// NFKC that matter for book titles.
String foldWidth(String text) {
  final out = <int>[];
  for (final rune in text.runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      out.add(rune - 0xFEE0);
    } else if (rune == 0x3000 || rune == 0x00A0) {
      out.add(0x20);
    } else if (rune >= 0xFF66 && rune <= 0xFF9D) {
      out.add(_halfWidthKana.runes.elementAt(rune - 0xFF66));
    } else if ((rune == 0xFF9E || rune == 0x3099 || rune == 0x309B) &&
        out.isNotEmpty &&
        _voiced(out.last) != null) {
      out.last = _voiced(out.last)!;
    } else if ((rune == 0xFF9F || rune == 0x309A || rune == 0x309C) &&
        out.isNotEmpty &&
        _semiVoiced(out.last) != null) {
      out.last = _semiVoiced(out.last)!;
    } else if (rune >= 0x2460 && rune <= 0x2473) {
      out.addAll('${rune - 0x2460 + 1}'.runes);
    } else if (rune >= 0x2160 && rune <= 0x217F) {
      // Roman numerals Ⅰ–Ⅿ and ⅰ–ⅿ
      final letters = _romanNumeralLetters[(rune - 0x2160) % 16];
      out.addAll((rune < 0x2170 ? letters : letters.toLowerCase()).runes);
    } else if (rune == 0x2026) {
      out.addAll('...'.runes);
    } else {
      out.add(rune);
    }
  }
  return String.fromCharCodes(out);
}

const _romanNumeralLetters = [
  'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', //
  'IX', 'X', 'XI', 'XII', 'L', 'C', 'D', 'M',
];

Map<int, int> _pairs(String from, String to) => {
      for (var i = 0; i < from.runes.length; i++)
        from.runes.elementAt(i): to.runes.elementAt(i),
    };

// カ → ガ, ウ → ヴ, か → が
final _voicedKana = _pairs(
  'カキクケコサシスセソタチツテトハヒフヘホウかきくけこさしすせそたちつてとはひふへほ',
  'ガギグゲゴザジズゼゾダヂヅデドバビブベボヴがぎぐげござじずぜぞだぢづでどばびぶべぼ',
);

// ハ → パ
final _semiVoicedKana = _pairs('ハヒフヘホはひふへほ', 'パピプペポぱぴぷぺぽ');

int? _voiced(int rune) => _voicedKana[rune];

int? _semiVoiced(int rune) => _semiVoicedKana[rune];

bool _isKanji(int rune) =>
    (rune >= 0x3400 && rune <= 0x9FFF) ||
    (rune >= 0xF900 && rune <= 0xFAFF) ||
    rune == 0x3005;

/// A title as it's compared: widths and old kanji folded, lower case,
/// katakana for hiragana, no spaces or punctuation, and no っ between a
/// kanji and ちゃ, ちゅ or ちょ, which some write and some don't (坊っちゃん
/// and 坊ちゃん). Elsewhere it tells words apart: 待って, 待て.
String foldTitle(String text) {
  final folded = foldWidth(text).toLowerCase();
  final out = <int>[];
  for (var rune in folded.runes) {
    rune = _kanji[rune] ?? rune;
    // ぁ–ゖ to ァ–ヶ
    if (rune >= 0x3041 && rune <= 0x3096) rune += 0x60;
    out.add(rune);
  }
  // ッ in ッチャ, ッチュ, ッチョ after a kanji
  for (var i = out.length - 3; i >= 1; i--) {
    if (out[i] == 0x30C3 &&
        _isKanji(out[i - 1]) &&
        out[i + 1] == 0x30C1 &&
        (out[i + 2] == 0x30E3 ||
            out[i + 2] == 0x30E5 ||
            out[i + 2] == 0x30E7)) {
      out.removeAt(i);
    }
  }
  return String.fromCharCodes(out).replaceAll(_punctuation, '');
}

/// A reading as it's compared. NDL Search writes readings as they sound
/// (the particle は as ワ, を as オ, ぢ as ジ) and without long vowels in
/// some records, so both sides get the same looser spelling.
String foldReading(String text) => foldTitle(text)
    .replaceAll('ー', '')
    .replaceAll('ワ', 'ハ')
    .replaceAll('エ', 'ヘ')
    .replaceAll('ヲ', 'オ')
    .replaceAll('ヂ', 'ジ')
    .replaceAll('ヅ', 'ズ');

const _romanNumerals = {
  'II': 2,
  'III': 3,
  'IV': 4,
  'VI': 6,
  'VII': 7,
  'VIII': 8,
  'IX': 9,
  'XI': 11,
  'XII': 12,
  'XIII': 13,
  'XIV': 14,
  'XV': 15,
  'XVI': 16,
  'XVII': 17,
  'XVIII': 18,
  'XIX': 19,
  'XX': 20,
};

/// What the user typed in the search field, e.g. "葬送のフリーレン 13巻"
class SearchQuery {
  SearchQuery._({
    required this.normalized,
    required this.core,
    this.volume,
    this.volumeLabel,
  });

  /// [query] with full-width letters and spaces folded, single spaces
  factory SearchQuery.parse(String query) {
    final normalized = foldWidth(query).trim().replaceAll(RegExp(r'\s+'), ' ');

    // "13", "13巻", "第13巻", "XIII" or 上 after a space; a number glued to
    // the title only with 巻 (not アポロ13); not a year
    final spaced = RegExp(
      r'\s(?:第)?(\d{1,3}|[IVXivx]{2,5}|上|中|下)(?:巻|集)?$',
    ).firstMatch(normalized);
    final glued = RegExp(r'(?:第)?(\d{1,3})巻$').firstMatch(normalized);
    final match = spaced ?? glued;

    if (match != null && match.start > 0) {
      final text = match.group(1)!;
      final number = int.tryParse(text) ?? _romanNumerals[text.toUpperCase()];
      final label = const ['上', '中', '下'].contains(text) ? text : null;
      if (number != null || label != null) {
        return SearchQuery._(
          normalized: normalized,
          core: normalized.substring(0, match.start).trim(),
          volume: number,
          volumeLabel: label,
        );
      }
    }
    return SearchQuery._(normalized: normalized, core: normalized);
  }

  final String normalized;

  /// Without the volume
  final String core;

  final int? volume;

  /// 上, 中 or 下
  final String? volumeLabel;

  bool get hasVolume => volume != null || volumeLabel != null;

  List<String> get tokens =>
      core.split(' ').where((e) => e.isNotEmpty).toList();
}

/// 1 for the same text, 0 for nothing in common: one minus the edit
/// distance over the length of the longer text
double similarity(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0;
  final x = a.runes.toList();
  final y = b.runes.toList();

  var previous = List<int>.generate(y.length + 1, (i) => i);
  for (var i = 1; i <= x.length; i++) {
    final current = List<int>.filled(y.length + 1, 0)..[0] = i;
    for (var j = 1; j <= y.length; j++) {
      current[j] = min(
        min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return 1 - previous.last / max(x.length, y.length);
}

final _kanjiRun = RegExp(r'[㐀-鿿々]{2,}');
final _katakanaRun = RegExp(r'[ァ-ヺー・]+');

/// Parts of a title that are likely spelled right, in the order they're
/// written: the words in kanji, and the pieces of katakana words of 3 or
/// more letters between ー and ・ ("ハリーポッターと賢者の意志" to "ポッタ",
/// "賢者", "意志"); else the pieces around ー, ・ and spaces ("ノルウェーの
/// 森" to "ノルウェ", "の森"). Empty when there's nothing to split.
List<String> searchFragmentList(String core) {
  final found = <int, String>{};
  for (final m in _kanjiRun.allMatches(core)) {
    found[m.start] = m.group(0)!;
  }
  for (final m in _katakanaRun.allMatches(core)) {
    var offset = m.start;
    for (final piece in m.group(0)!.split(RegExp(r'[ー・]'))) {
      if (piece.runes.length >= 3) found[offset] = piece;
      offset += piece.length + 1;
    }
  }
  final ordered = (found.keys.toList()..sort()).map((k) => found[k]!).toList();
  if (ordered.length >= 2) return ordered.take(4).toList();

  final pieces =
      core.split(RegExp(r'[ー・\s]')).where((e) => e.runes.length >= 2).toList();
  return pieces.length >= 2 ? pieces : const [];
}

// small kana after は: "はっ", "はゃ" are in a word, not a particle
final _smallKana = RegExp('[ぁぃぅぇぉっゃゅょゎ]');

/// A title typed in hiragana with the particles は, へ and を as NDL Search
/// has them in readings, which are written as they sound: "よるはみじかし"
/// is found as "よるわみじかし". Only what can be told to be a particle
/// changes: を anywhere, へ at the end of a word, and は when it's the
/// only one past the start of a word ("わがはいはねこである" can't be told).
/// Null when there's nothing to change.
String? spokenKana(String core) {
  if (!RegExp(r'^[ぁ-ゖァ-ヺー\s]+$').hasMatch(core)) return null;
  final chars = core.split('');
  bool wordStart(int i) => i == 0 || chars[i - 1].trim().isEmpty;
  bool wordEnd(int i) => i == chars.length - 1 || chars[i + 1].trim().isEmpty;

  final ha = [
    for (var i = 0; i < chars.length; i++)
      if (chars[i] == 'は' &&
          !wordStart(i) &&
          !(i + 1 < chars.length && _smallKana.hasMatch(chars[i + 1])))
        i,
  ];
  var changed = false;
  for (var i = 0; i < chars.length; i++) {
    final spoken = chars[i] == 'を'
        ? 'お'
        : chars[i] == 'へ' && !wordStart(i) && wordEnd(i)
            ? 'え'
            : chars[i] == 'は' && ha.length == 1 && ha.first == i
                ? 'わ'
                : null;
    if (spoken != null) {
      chars[i] = spoken;
      changed = true;
    }
  }
  return changed ? chars.join() : null;
}

/// Parts of a title that are likely spelled right, to search when the
/// whole title finds nothing: the words in kanji ("成瀬は天下を取りに行く"
/// to "成瀬 天下"), or else the pieces around ー and ・ ("ノルウェーの森"
/// to "ノルウェ の森"). Null when there's nothing to split.
String? searchFragments(String core) {
  final fragments = searchFragmentList(core);
  return fragments.isEmpty ? null : fragments.join(' ');
}

final _sokuonAfterKanji = RegExp(r'([㐀-鿿豈-﫿々])っ(?=ち[ゃゅょ])');
final _chaAfterKanji = RegExp(r'([㐀-鿿豈-﫿々])(ち[ゃゅょ])');

/// The title with っ between a kanji and ちゃ, ちゅ or ちょ the other way, as
/// NDL Search finds only the spelling typed: "坊ちゃん" to "坊っちゃん" and
/// back. Null when there's no other spelling.
String? sokuonVariant(String core) {
  if (_sokuonAfterKanji.hasMatch(core)) {
    return core.replaceAllMapped(_sokuonAfterKanji, (m) => m.group(1)!);
  }
  if (_chaAfterKanji.hasMatch(core)) {
    return core.replaceAllMapped(
        _chaAfterKanji, (m) => '${m.group(1)}っ${m.group(2)}');
  }
  return null;
}
