# よみごろの共通基盤とクライアント

2026年12月16日時点の構成と、今後の移行案をまとめる。利用者がアカウントを作らずに端末内で読書を記録でき、バックアップで端末を移れることを優先する。

## 現在の境界

[Enteのモノレポ](https://github.com/ente-io/ente)を参考に、共通処理と各クライアントを同じリポジトリで管理する。既存のFlutterプロジェクトはルートに残す。これによりOpenreadsの修正を元のパスで比較でき、AndroidとiOSのビルド手順も保てる。

| 場所 | 責務 |
|---|---|
| [core/backup](../core/backup) | Go標準ライブラリでv5ファイルを読み、本の追加とページ記録を反映した新しいファイルを返す。画面・ブラウザ・DBに依存しない |
| [core/testdata](../core/testdata) | GoとFlutterから読み取る、架空の読書記録を使った実際のWeb出力 |
| [shelfweb](../shelfweb/README.md) | WebAssemblyとの受け渡し、画面、端末保存、オフライン起動、静的配信 |
| [lib](../lib)、android、ios | Flutterの画面とモバイル機能、SQLite、ファイル管理、Dartでのバックアップ作成・復元 |

現在Goの処理を実行するのはWeb版。モバイル版と共有しているのはファイル形式と検証用データ。モバイルの普段のページ記録は引き続きSQLiteの対象行を更新する。大きな表紙を含むZIPを操作ごとに作り直す方式をモバイルに持ち込まない。

## 互換性を確認する

リポジトリのルートで次を実行する。Go 1.24以降は共通基盤のテストとWebビルドに使う。

```sh
go test ./core/...
sh shelfweb/build.sh
flutter test test/ui/web_backup_test.dart test/ui/restore_plan_test.dart
```

共有サンプルでは『銀河鉄道の夜』を同じ日に15ページ、55ページの順に記録し、『雪国』を積読に追加した。日別ログは0から55までの1件になる。ブラウザで同じ操作をして保存したコピーも次のように検査できる。

```sh
flutter test --dart-define=WEB_V5_SAMPLE=/path/to/sample.backup test/ui/web_backup_test.dart
```

## 次に共通化する候補

1. 日別ログの計算を、同日更新・ページの訂正・日付変更・再読の例で両言語から検証する。日付は端末の現地日を使う。
2. 書名の正規化と版の判定を、ISBNのない本、巻違い、同名異著者を含む共通サンプルで検証する。各検索先への通信やキー管理は別に扱う。
3. 同じ実装をモバイルでも呼ぶ価値があるか、代表的な本棚で処理時間、ピークメモリ、配布サイズ、AndroidとiOSのビルド負担を測って判断する。GoやRustのネイティブ連携は未導入。
4. モバイルのディレクトリ移動は、[上流の修正の取り込み](upstream-sync.md)とリリース手順にかかる手間を見て判断する。同期サービスを設ける場合も、端末内の保存とファイル移行は単独で使えるようにする。

## 鑑賞記録の共通規則

映画などの鑑賞記録は、規則を先に [core/diary](../core/diary) に置き、Dartの [diary_rules.dart](../lib/logic/diary/diary_rules.dart) と同じ [共通の例](../core/testdata/diary.json) で検証する。検証、並び順、作品の要約のほか、鑑賞の番号、作品一覧の並び、題名の候補、題名の照合も共通規則に含める。Wikidataで見つけた項目の並び替えと作品への変換も共通規則に置き、[別の例](../core/testdata/wikidata.json) で検証する。通信はクライアントが持つ。設計は [鑑賞記録の設計](media-diary.md) を参照。

```sh
go test ./core/diary
flutter test test/logic/diary/diary_rules_test.dart test/logic/diary/diary_wikidata_test.dart
```

## 本棚検索の共通テスト

[検索例](../core/testdata/shelf_search.json)はモバイルとWebの双方で実行する。著者と書名の複数語検索、かな、全角文字、旧字体、書名優先の順序を確認する。Webの検索対象は書名・副題・著者、バックアップ内の書名と著者の読み仮名、ISBN。モバイルではさらにメモや出版社なども検索できる。外部APIへの書誌検索はこのテストの対象に含めない。

```sh
node shelfweb/search_test.mjs
flutter test test/core/helpers/shelf_search_test.dart
```

## ISBNの扱い

[共通のISBN例](../core/testdata/isbn.json) の各行は入力と保存用ISBN-13の組。空文字は無効な入力を表す。[Flutter](../lib/core/helpers/isbn.dart) と [Web](../shelfweb/site/isbn.js) は入力時に全角数字やハイフンを処理し、検査数字を確認してISBN-10をISBN-13に変換する。Flutterの既存の `normalizeISBN` は書式の変換のみなので、登録候補には先に `isISBN` を使う。[Go](../core/isbn) は新規登録時の保存境界で正規のISBN-13だけを受け取る。既存のバックアップ内の値は読み込み時に書き換えない。

上記のGoとNodeのテストに加えて `flutter test test/core/helpers/isbn_test.dart` で同じ例を検証する。
