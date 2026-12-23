<div align="center">

<img src="doc/media/icon.png" width="112" alt="">

# よみごろ

**積んだ本にも、読みごろがある。**

日本の本のための読書記録アプリ。映画・ドラマ・アニメの鑑賞記録も付けられます。

*A home for the Japanese books you read — and the films and series you watch.*

[![最新リリース](https://img.shields.io/github/v/release/sora-grayscale/yomigoro?label=%E6%9C%80%E6%96%B0%E7%89%88&color=1F3A5F)](https://github.com/sora-grayscale/yomigoro/releases/latest)
[![License: GPL v2](https://img.shields.io/badge/license-GPL--2.0-1F3A5F)](LICENSE)

<a href='https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22software.mdev.bookstracker.ja%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fsora-grayscale%2Fyomigoro%22%2C%22author%22%3A%22sora-grayscale%22%2C%22name%22%3A%22%E3%82%88%E3%81%BF%E3%81%94%E3%82%8D%22%2C%22additionalSettings%22%3A%22%7B%5C%22autoApkFilterByArch%5C%22%3Atrue%7D%22%7D'><img height=56 alt='Obtainium で入れる' src='https://raw.githubusercontent.com/mateusz-bak/openreads/master/doc/obtainium/get-it-on-obtainium.png'/></a>
&nbsp;
<a href="https://github.com/sora-grayscale/yomigoro/releases/latest"><img height=56 alt="APK をダウンロード" src="https://img.shields.io/badge/APK-%E3%83%80%E3%82%A6%E3%83%B3%E3%83%AD%E3%83%BC%E3%83%89-F08A3C?style=for-the-badge&logo=android&logoColor=white"/></a>

<img src="doc/media/screens.png" width="760" alt="本棚、鑑賞記録、統計のカレンダーの画面">

</div>

広告もアカウント登録もありません。本棚も鑑賞記録も端末の中に保存されます。オープンソースの読書記録アプリ [Openreads](https://github.com/mateusz-bak/openreads) をもとに、日本の本と日本の読み方に合わせて作り直しました。

<details>
<summary>画面をひととおり見る</summary>
<br>
<div align="center"><img src="doc/media/tour.webp" width="300" alt="本棚、鑑賞記録の時系列・作品ごと・観たい、統計の画面を順に表示するスライド"></div>
</details>

## できること

### 📚 読了・読書中・積読・ほしい本を、ひとつの本棚に

- 本棚には読了・読書中・積読・ほしいのタブがあります。まだ持っていない本は「ほしい」に入れておけます。途中でやめた本は「中断」にでき、右上のメニューから見られます。タブの順番と、出すかどうかは設定で変えられます。
- 本棚の上に最近読んだ「読書中」の本が表示されます。タップで詳細を開き、鉛筆ボタンでページ数を記録できます。表示設定で非表示にもできます。
- 表紙のない本には、題名と著者名を入れた表紙が付きます。
- 読了画面では星半分ずつ評価を付けられます。評価は任意です。積読から次の本が提案されたら、チェックを入れて「読み終えた」を押すと、その本の詳細が開きます。
- 表示設定のプレビューで、リストやグリッドの見え方を確認できます。
- 総ページ数と現在のページを登録すると、一覧でも進み具合が分かります。よく見る本は上に固定できます。
- 書名や著者を五十音順に並べられ、読みがなでも検索できます。電子書籍の印や「完結」「マンガ」などのタグも付けられます。

### 🔎 日本の本を、探しやすく

- **複数冊をまとめて登録**。日本語の検索結果で追加できる候補が2冊以上あれば、「まとめて選ぶ」から複数冊を登録できます。同じシリーズを巻順に確認し、ほかの作品が混じっているときはシリーズごとに選べます。同じシリーズで巻番号が重ならない候補が3冊以上あると、「何巻まで」から途中の巻まで選べます。対象は読み込み済みの候補です。同じ巻に複数の版があれば、版を個別に確認してください。
- **検索から続けて登録**。書名・著者・有効なISBNがある日本語の候補は「積読に追加」か「読了に追加」を選べます。同じ一覧から続けて選ぶか、画面上部の「次を検索」で別の本を探せます。読了日は空欄なので、昔読んだ本をまとめて登録しても今年の読了冊数には加算されません。「ほしい」のタブから開いたときは「ほしい本に追加」になります。登録直後は「元に戻す」で取り消せます。状態やタグを選んでから登録したいときは、書名か「確認して追加」をタップします。
- **入力中のタイトル候補**。本の検索画面で「すべて」または「タイトル」を選ぶと、取得済みの本から候補を表示します。右上の稲妻ボタンで先読みをオンにすると、日本語を含む2文字以上の入力が変換確定後に約0.3秒止まった時点でジャパンサーチにも問い合わせます。初期設定はオフです。
- **検索中でも本を選べます**。NDL サーチの応答を待つ間にジャパンサーチの全国書誌と Open Library でも探し、届いた候補から表示します。同じ ISBN の本はまとめ、別の巻や版は分けて表示します。
- **あいまい検索**：[国立国会図書館サーチ（NDL サーチ）](https://ndlsearch.ndl.go.jp/)の結果を、探している本に近い順に並べ直します。全角と半角、旧字体、ひらがなとカタカナ、句読点、「上・下」や「13 巻」などの巻数、「書名 著者名」の順番の違いを気にせず探せます。
- **バーコード**：1 冊ずつのほか、続けて何冊も読み取ってまとめて登録できます。
- **ほかのアプリから共有して追加**（Android）：Amazon アプリやブラウザで本のページを共有し、「本を追加」を選ぶと、ほしい本か積読として登録できます。
- 書名・巻数・著者・出版社・レーベル・発売日・ページ数・読みがなが入ります。

### 🎬 映画・ドラマ・アニメの記録

いつ何を観て、何を感じたかを「鑑賞」タブに残せます。題名だけでも記録でき、感想・★・場所・一緒に観た人はあとからでも足せます。

- **題名を打つと作品が見つかります**。Wikidata から公開年や監督が入ります。通信がなくても、見つからない作品でも、手入力で記録できます。
- **2 つの見方**：記録は、日付順と、表紙が並ぶ作品ごとの表示をボタン 1 つで切り替えられます。同じ作品をまた観ると、作品の画面に 1 回目からの感想が並びます。
- **観たい**：気になる作品を入れておけます。観た記録を付けると自動で外れます。
- **ポスター**：表示するかどうかを最初に選べます。見つからない作品には、題名を入れた表紙が付きます。
- 日付は「2001 年」「2001 年 7 月」のように、覚えているところまでで記録できます。

### 📖 シリーズと新刊

- シリーズを巻数順にまとめます。自動でまとまらないものは手でまとめられます。
- 登録したシリーズの新刊を NDL サーチで探します。
- 書店や図書館でバーコードを続けて読み取ると、もう持っている本か、シリーズのどの巻を持っているかがすぐわかります。

### 🗓 振り返る

- 読んだ冊数とページ数、平均、最も長い本や最も速く読んだ本を、年ごとに見られます。
- 月別のグラフを押すと、その月に読み終えた本が開きます。
- **本も映画も、ひとつのカレンダーに**。読み終えた日と観た日に表紙が並び、読んだ日は線でつながります。日を押すと、その日の感想や読んだページ数が開きます。
- 1 年の読書目標と、1 年のまとめ画像。
- 積読と読了の山の高さ、マンガの冊数、よく読む著者・出版社・タグ。

### 🤝 友達と読書カードを交換する

友達と「読書カード」を交換すると、相手が最近読み始めた本・読み終えた本と、気に入った本がわかります。気になった本は、そのまま「ほしい本」に追加できます。

映画・ドラマ・アニメも、選べば共有できます。友達が観た作品と観たい作品が表紙で並び、2 人とも観たい作品は「一緒に観たい」にまとまります。

- 友達とは、会って QR コードを読み取り合って追加します。カードは署名と暗号化をしてあり、追加した友達だけが読めます。
- カードは LINE やメールで `.orcard` ファイルとして送るか、オンにすれば Nostr のリレーを通して自動で交換します。追加や変更の 5 分後に送り、「今すぐ共有」で待たずに送ることもできます。受け取った `.orcard` は Android でも iPhone でも「よみごろ」で開いて取り込めます。
- カードに入るのは読了・読書中の本（積読・中断・ほしい本は選んだときだけ）の書名・著者・ISBN・日付・評価です。メモ・感想・表紙と、「非公開」タグを付けた本は入りません。
- 何を共有するかは「友達に共有するもの」で選べます（友達タブのカードのボタンか、設定から）。観た作品と観たい作品は、それぞれオンにしたときだけ入ります（初めはオフ）。入るのは題名・公開年・種類・作品の番号と、観た作品の最後に観た日・評価です。感想・場所・一緒に観た人・話数は入りません。作品を 1 つずつ外すこともできます。

## インストール

### Android

[Releases](https://github.com/sora-grayscale/yomigoro/releases/latest) から APK を入れられます。たいていの端末は `arm64-v8a` を選んでください。[Obtainium](https://github.com/ImranR98/Obtainium) を使うと、新しい版が出たときに自動で更新できます（上のボタンか、Obtainium で `https://github.com/sora-grayscale/yomigoro` を追加）。

本家の Openreads とは別のアプリ（`software.mdev.bookstracker.ja`）なので、並べて入れられます。

### iPhone

App Store にはありません。無料の Apple アカウントと [SideStore](https://sidestore.io/) で、自分の iPhone（iOS 15 以上）に入れます。[AltStore](https://altstore.io/) でも同じように入ります。

1. パソコンで SideStore を iPhone に入れます（初回だけ。[手順](https://docs.sidestore.io/docs/installation/prerequisites)）。
2. SideStore のソース（Sources）に次の URL を追加すると、「よみごろ」が一覧に出て、そこから入れられます。新しい版が出ると SideStore の更新に並びます。
   ```
   https://github.com/sora-grayscale/yomigoro/releases/latest/download/sidestore.json
   ```
   ソースを使わない場合は、iPhone の Safari で [Releases](https://github.com/sora-grayscale/yomigoro/releases/latest) から `openreads-<版>-unsigned.ipa` をダウンロードし、SideStore の「My Apps」で「＋」を押して選びます。
3. 無料アカウントの署名は 7 日で切れます。SideStore が自動で署名し直すので、SideStore 用の VPN をオンにしてときどき SideStore を開いてください。入れられるアプリは SideStore を含めて 3 つまでです。この VPN は端末の中で折り返すだけで、外には通信しません。[LocalDevVPN](https://github.com/jkcoxson/LocalDevVPN) は 2026 年 12 月に App Store から消えたので、入れ方は SideStore の案内に従ってください。同じ LAN の Linux 機で [折り返し用のツール](https://github.com/xddxdd/sidestore-vpn) を動かすと、VPN アプリなしでも更新できます。

更新しても本棚はそのまま残ります。IPA とソースはリリースの公開後に別のジョブで作るので、APK より遅れて添付されます。

Android 版との違い：ほかのアプリから本のページを共有して追加する機能はありません。友達の `.orcard` は「ファイル」アプリや共有メニューから「よみごろ」で開くと取り込めます。

### ファイルの検証（任意）

v2.13.0-ja.54 以降の APK と IPA には、GitHub Actions がこのリポジトリのどのコミットから作ったかの署名（attestation）が付きます。[GitHub CLI](https://cli.github.com/) で確かめられます。

```sh
gh attestation verify <ファイル> -R sora-grayscale/yomigoro
```

GitHub Actions が使えず、手元の Mac で作って添付した IPA には付きません。

### 機種変更に備える

「設定 › バックアップ › バックアップを共有・保存」で、端末の外にもバックアップを保存できます。自動同期はありません。保存先にファイルがあることを確認してください。バックアップには非公開の本、読書メモ、鑑賞記録も含まれます。復元すると現在の本棚が置き換わるため、先に移行先の本棚も保存してください。

### Openreads から移る

Openreads の「設定 › バックアップ」でバックアップを作り、よみごろで復元してください。反対に、よみごろのバックアップを Openreads で復元すると、読書メモや鑑賞記録など、よみごろだけの項目は引き継がれません。

## プライバシー

本棚と鑑賞記録は端末の中に保存され、アカウントも利用状況の送信もありません。本や作品を探すときなどに、次のサービスへ問い合わせます。

| 問い合わせ先 | 送るもの | いつ |
|---|---|---|
| [NDL サーチ](https://ndlsearch.ndl.go.jp/) | 検索語、ISBN | 本を探すとき、新刊を確認するとき、表紙を探すとき |
| [ジャパンサーチ](https://jpsearch.go.jp/) | 検索語 | 日本語の本を探すとき、全国書誌の候補を取得するため。先読みをオンにすると検索ボタンを押す前の入力も送信 |
| [openBD](https://openbd.jp/) | ISBN | ISBN で探すとき、ジャパンサーチや Open Library の日本語版候補を選んだとき、表紙を探すとき |
| [版元ドットコム](https://www.hanmoto.com/) | ISBN | 表紙を探すとき |
| [Open Library](https://openlibrary.org/) | 検索語、ISBN | 日本語の検索で候補を補うとき、日本語を含まない言葉で探すとき、ほかで見つからないとき、表紙を探すとき |
| amzn.asia・amzn.to・a.co | 共有された短縮リンク | 短縮リンクを共有されたとき（転送先のアドレスだけを読み、Amazon の商品ページは読み込みません。amzn.to は Bitly のサービスです） |
| [Wikidata](https://www.wikidata.org/)・[日本語版 Wikipedia](https://ja.wikipedia.org/) | 鑑賞記録で打った題名。本の検索では最初の空白までの言葉（日本語版 Wikipedia だけ） | 作品を探すとき。初めての前に案内を出し、設定で止められます。感想や日付は送りません。本は、検索してもジャパンサーチに見つからず、略称かもしれないとき（案内は出しません。同じ設定で止められます） |
| Wikidata・[TMDB](https://www.themoviedb.org/)・[TVmaze](https://www.tvmaze.com/)・[Wikimedia Commons](https://commons.wikimedia.org/) | 作品の番号、画像の名前 | 作品のポスターの表示をオンにしたときだけ。友達の作品の分は、別にオンにしたときだけ |
| Nostr のリレー（`nos.lol`、`yabu.me`、`relay.damus.io`） | 暗号化した読書カード | 読書カードの自動交換をオンにしたときだけ |

友達用の鍵はバックアップに含めません。アプリを入れ直すと鍵が変わるので、友達にもう一度追加してもらう必要があります。

## データの出典

| 提供元 | 使うもの |
|---|---|
| [国立国会図書館サーチ](https://ndlsearch.ndl.go.jp/help/api) | 書誌情報（書名・著者・巻数・読みがななど）、表紙 |
| [ジャパンサーチ](https://jpsearch.go.jp/database/bibnl) | 国立国会図書館の全国書誌（検索用に加工） |
| [openBD](https://openbd.jp/) | 書誌情報、表紙 |
| [版元ドットコム](https://www.hanmoto.com/) | 表紙 |
| [Open Library](https://openlibrary.org/) | 書誌情報、表紙 |
| [Wikidata](https://www.wikidata.org/) | 映画・ドラマ・アニメの題名、公開年、監督など |
| [TMDB](https://www.themoviedb.org/) | 映画・ドラマ・アニメのポスター |
| [TVmaze](https://www.tvmaze.com/)（CC BY-SA） | ドラマ・アニメのポスター |
| [Wikimedia Commons](https://commons.wikimedia.org/) | 自由に使える映画のポスター |

それぞれの利用条件に従って使っています。書誌データの出典はアプリの「設定 › アプリについて › 書誌データの出典」に、ポスターの提供元も設定に表示しています。

This product uses the TMDB API but is not endorsed or certified by TMDB.

## 開発

[共通基盤・モバイル版・Web版の構成](docs/architecture.md)、[鑑賞記録の設計](docs/media-diary.md)、[Openreadsの更新記録](docs/upstream-sync.md) をまとめています。

```sh
git clone --recurse-submodules https://github.com/sora-grayscale/yomigoro.git
cd yomigoro
./submodules/flutter/bin/flutter run
```

- `submodules/flutter` はリリースと同じ版の Flutter です。`git pull` の後は `git submodule update --init` で更新してください。
- Android のデバッグ版は別のアプリ（灰色のアイコン、「よみごろ Debug」）として入るので、普段のデータには影響しません。
- iPhone 版は `flutter build ios --release --no-codesign` で作ります（Xcode と、Xcode 側で iOS プラットフォームの追加が必要）。配り方は [iPhone 配信の比較](docs/iphone-distribution.md) にまとめています。GitHub Actions が落ちた時や急ぐ時は、タグをチェックアウトして `tool/release_ios.sh <タグ名>` を実行すると、手元の Mac で作った IPA と `sidestore.json` をリリースに付けられます（この IPA に attestation は付きません）。GitHub Actions で作り直すときは、失敗した実行を再実行するか、`gh workflow run build_ios.yml --ref <タグ名> -f tag=<タグ名>` でタグから実行してください。別のブランチから実行すると attestation は付きません。
- テストは `./submodules/flutter/bin/flutter test` で実行します。
- アイコンは `tool/make_icons.py` で作っています。
- `v<本家のバージョン>-ja.<番号>`（例：`v2.13.0-ja.45`）のタグを push すると、GitHub Actions が APK をビルド・署名して Releases に公開し、続けて未署名の iPhone 用 IPA を添付します。タグを付ける前に `docs/releases/<タグ名>.md` をコミットしておくと、その内容がリリースの説明になります。

要望や不具合は [Issues](https://github.com/sora-grayscale/yomigoro/issues) にどうぞ。

## ライセンスと謝辞

GNU General Public License v2.0（[LICENSE](LICENSE)）です。各リリースのソースコードは [Releases](https://github.com/sora-grayscale/yomigoro/releases) から、Openreads からの変更点は git の履歴から確認できます。

よみごろは、[Mateusz Bąk](https://github.com/mateusz-bak) さんと貢献者の皆さんによる [Openreads](https://github.com/mateusz-bak/openreads) をもとにしています。Openreads は [Google Play](https://play.google.com/store/apps/details?id=software.mdev.bookstracker)、[F-Droid](https://f-droid.org/packages/software.mdev.bookstracker)、[App Store](https://apps.apple.com/app/id6476542305) で配布されていて、[GitHub Sponsors](https://github.com/sponsors/mateusz-bak) から支援できます。
