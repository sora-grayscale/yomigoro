// How often the diary's title search gives the work meant, for titles as
// people type them. Asks Wikimedia, two titles at a time:
//   dart run tool/diary_search_benchmark.dart [--held-out]
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/resources/wikidata_search.dart';

// typed, then titles the work meant may have
const asTyped = [
  ['君の名は', '君の名は。'],
  ['きみのなは', '君の名は。'],
  ['シンゴジラ', 'シン・ゴジラ'],
  ['ゴジラ-1.0', 'ゴジラ-1.0'],
  ['ゴジラマイナスワン', 'ゴジラ-1.0'],
  ['逃げ恥', '逃げるは恥だが役に立つ'],
  ['半沢', '半沢直樹'],
  ['鬼滅', '鬼滅の刃'],
  ['鬼滅の刃 無限列車', '劇場版 鬼滅の刃 無限列車編', '劇場版「鬼滅の刃」無限列車編'],
  ['無限城編', '劇場版「鬼滅の刃」無限城編', '劇場版「鬼滅の刃」無限城編 第一章 猗窩座再来'],
  ['ふりーれん', '葬送のフリーレン'],
  ['フリーレン', '葬送のフリーレン'],
  ['推しの子', '【推しの子】'],
  ['呪術廻戦0', '劇場版 呪術廻戦 0'],
  ['エヴァ', '新世紀エヴァンゲリオン'],
  ['シンエヴァ', 'シン・エヴァンゲリオン劇場版𝄇', 'シン・エヴァンゲリオン劇場版'],
  ['はりーぽったー', 'ハリー・ポッターと賢者の石'],
  ['ハリーポッター 賢者', 'ハリー・ポッターと賢者の石'],
  ['スターウォーズ', 'スター・ウォーズ', 'スター・ウォーズ エピソード4/新たなる希望'],
  ['トップガン', 'トップガン'],
  ['トップガン マーヴェリック', 'トップガン マーヴェリック'],
  ['インセプ', 'インセプション'],
  ['インターステラ', 'インターステラー'],
  ['国宝', '国宝'],
  ['万引き家族', '万引き家族'],
  ['カメ止め', 'カメラを止めるな!'],
  ['カメラを止めるな', 'カメラを止めるな!'],
  ['スラムダンク', 'THE FIRST SLAM DUNK', 'スラムダンク', 'SLAM DUNK'],
  ['ファーストスラムダンク', 'THE FIRST SLAM DUNK'],
  ['となりのととろ', 'となりのトトロ'],
  ['トトロ', 'となりのトトロ'],
  ['ラピュタ', '天空の城ラピュタ'],
  ['vivant', 'VIVANT'],
  ['アンナチュラル', 'アンナチュラル'],
  ['ブレイキングバッド', 'ブレイキング・バッド'],
  ['ストレンジャーシングス', 'ストレンジャー・シングス 未知の世界', 'ストレンジャー・シングス'],
  ['イカゲーム', 'イカゲーム'],
  ['オッペンハイマー', 'オッペンハイマー'],
  ['侍タイムスリッパー', '侍タイムスリッパー'],
  ['ララランド', 'ラ・ラ・ランド'],
];

// written after the search was made for the cases above, to tell whether
// it only fits those: --held-out
const heldOut = [
  ['タイタニック', 'タイタニック'],
  ['もののけ', 'もののけ姫'],
  ['かぐや姫の物語', 'かぐや姫の物語'],
  ['すずめの戸締', 'すずめの戸締まり'],
  ['てんきのこ', '天気の子'],
  ['ばっくとぅざふゅーちゃー', 'バック・トゥ・ザ・フューチャー'],
  ['ロードオブザリング', 'ロード・オブ・ザ・リング'],
  ['アベンジャーズ エンドゲーム', 'アベンジャーズ/エンドゲーム', 'アベンジャーズ・エンドゲーム'],
  ['スパイダーマン ノーウェイホーム', 'スパイダーマン:ノー・ウェイ・ホーム'],
  ['ジョーカー', 'ジョーカー'],
  ['パラサイト', 'パラサイト 半地下の家族'],
  ['ドライブマイカー', 'ドライブ・マイ・カー'],
  ['PERFECT DAYS', 'PERFECT DAYS'],
  ['ルックバック', 'ルックバック'],
  ['進撃', '進撃の巨人'],
  ['ワンピース フィルムレッド', 'ONE PIECE FILM RED'],
  ['まどマギ', '魔法少女まどか☆マギカ'],
  ['コードギアス', 'コードギアス 反逆のルルーシュ'],
  ['spy family', 'SPY×FAMILY'],
  ['ぼっちざろっく', 'ぼっち・ざ・ろっく!'],
  ['あまちゃん', 'あまちゃん'],
  ['虎に翼', '虎に翼'],
  ['silent', 'silent', 'Silent'],
  ['孤独のグルメ', '孤独のグルメ'],
  ['ゲームオブスローンズ', 'ゲーム・オブ・スローンズ'],
  ['愛の不時着', '愛の不時着'],
  ['ウォーキングデッド', 'ウォーキング・デッド'],
  ['踊る大捜査線', '踊る大捜査線'],
  ['レミゼ', 'レ・ミゼラブル'],
  ['七人の侍', '七人の侍'],
];

Future<void> main(List<String> args) async {
  final cases = args.contains('--held-out') ? heldOut : asTyped;
  var first = 0, listed = 0, failed = 0;
  final times = <int>[];
  final lines = List.filled(cases.length, '');
  Future<void> run(int start) async {
    final search = WikidataSearch();
    for (var i = start; i < cases.length; i += 2) {
      final c = cases[i];
      final watch = Stopwatch()..start();
      final works = await search.search(c.first);
      final ms = watch.elapsedMilliseconds;
      times.add(ms);
      final titles = [for (final w in works ?? const []) '${w.work['title']}'];
      final meant = c.skip(1).map(diaryFold).toSet();
      final at = titles.indexWhere((t) => meant.contains(diaryFold(t)));
      if (works == null) failed++;
      if (at == 0) first++;
      if (at >= 0) listed++;
      lines[i] = '${works == null ? 'E' : at < 0 ? '-' : at + 1}\t'
          '$ms ms\t${c.first}\t${titles.join(' | ')}';
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    search.close();
  }

  await Future.wait([run(0), run(1)]);
  print(lines.join('\n'));
  times.sort();
  print('first $first, listed $listed of ${cases.length}, failed $failed, '
      'median ${times[times.length ~/ 2]} ms');
}
