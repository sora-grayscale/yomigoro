# 観た・読んだものをまとめてアプリに入れる手順

手元にばらばらにある「観た・読んだ」の記憶や記録を、会話で思い出し、調べ、よみごろに一括で取り込むまでの流れ。
2026-12 に本 359 冊・漫画 90 作品・映画とアニメ 320 作品を入れたときの形を、そのまま道具にした。
対象を替える（Web から落としたもの、homelab の中で作ったものなど）ときは、「候補を出す」と「調べる」の
2 段だけ差し替えればよい。あとの段は形式が決まっている。

```
候補を出す ─ 選ぶ(pick.py) ─ 調べる(JSON) ─ 組む(build.py) ─ ポスター(posters.py) ─ 取り込む(アプリ)
```

道具は `tool/import/` にある。データは repo の外（例: `~/yomigoro-import/`）に置く。個人の記録なので commit しない。

## 1. 候補を出す

1 行 1 件のテキストを作る。先頭に「映画｜」「アニメ｜」「漫画｜」のような種別を付けてもよい（pick.py はそのまま表示する）。
シリーズには「（3部作）」「（S1-S3）」「（全36巻）」のように数を添えると、途中までのものを選ぶときに迷わない。

- すでに聞いたものは出さない。選ばれなかった行は「未読・未見」の答えなので、次の候補からも外す。
- 一度入れた作品の続き（2 期・続編）は候補に出さない。どこまで観たかは別にまとめて聞く。
- アニメと漫画は分けず、1 題名 1 作品として聞く。どの形で観たかはあとで扱う。

## 2. 選ぶ — `pick.py`

```
python3 tool/import/pick.py 候補.txt
```

端末で動く。j/k か矢印で移動、space で「最後まで」、h で「途中まで」、m でメモ（「3巻まで」「S2まで」）、
a で全部、enter で保存、q で保存せず終了。同じ場所に `候補.chosen.txt`（題名・状態・メモのタブ区切り）ができる。
もう一度開くと前の印が残っているので、途中で保存して続けられる。

## 3. 調べる — JSON

選ばれた題名を、下の形の JSON 配列にする。1 ファイルにまとめても、回ごとに分けてもよい（`books-3.json` のように）。
出所は何でもよい。2026-12 は軽いモデルの subagent に 20〜50 件ずつ渡し、Web 検索で埋めさせた。

本と漫画（`books-*.json`・`manga-*.json`）。漫画は作品ごとに 1 巻だけ。

| key | 内容 |
|---|---|
| title, title_reading | 題名と読み（ひらがな） |
| author, author_reading | 著者と読み |
| publisher, isbn, publication_date, pages | 版元・ISBN-13（数字だけ）・刊行日・頁数 |
| volumes, first_published | 巻数・原著の年 |
| olid, note | Open Library の ID（無ければ null）・メモ |

映画とアニメ（`films-*.json`・`anime-*.json`）。

| key | 内容 |
|---|---|
| title, original_title, year, creators | 邦題・原題・公開年・監督やスタジオ |
| wikidata, imdb, tmdb_movie, mal, tvmaze | 外部 ID。`wikidata`（Q 番号）があればアプリがポスターや種類を補える |
| wikipedia_ja, poster_page | 日本語版の記事 URL と、ポスター画像の File: ページの URL（posters.py が使う） |
| season, note | 2 期以降なら `season`。build.py はそれを `seasons.json` に退避して作品にはしない |

調べ方の注意。日本の本は openBD（`https://api.openbd.jp/v1/get?isbn=`）と NDL が確か。hanmoto.com・kodansha.co.jp・shueisha.co.jp は
自動取得を拒む。Wikidata と Wikipedia は同じ IP から同時に叩くと 429 を返すので、1 秒 1 回に抑え、並列にしない。

## 4. 組む — `build.py`

```
python3 tool/import/build.py ~/yomigoro-import
```

`out/` に 3 つできる。

- `books.csv` — Openreads の CSV。本は tags が「本」、漫画は「漫画」で、全部「読んだ」。ISBN か題名で重複を除く。
  アプリの「Openreads CSV をインポート」で入り、そのあと ISBN から表紙を探す（日本の本は openBD、ほかは Open Library）。
- `works.json` — 鑑賞記録の取り込み（形式は [media-diary.md](media-diary.md) の「取り込み」）。映画は `movie`、アニメは `anime`。
  外部 ID が同じか、題名と年が同じものは 1 作品にまとめる。`out/covers/` にポスターがあれば `cover` に書く。
- `works.yomigoro-works.zip` — `works.json` と、使うポスターだけを詰めた ZIP。鑑賞記録の取り込みボタンで入る。

## 5. ポスター — `posters.py`

```
python3 tool/import/posters.py ~/yomigoro-import
```

`works.json` の作品ごとに、調査の `poster_page` → 英語版記事の先頭画像 → 日本語版記事の先頭画像の順で探し、
縦長で 2 MiB 以下の JPEG/PNG/WebP だけを `out/covers/<Q番号>.<拡張子>` に置く。1 秒 1 回、429 は待って再試行。
終わったら `build.py` をもう一度回すと ZIP に入る。取れなかった分は `out/posters.log` に `none` で残る。
ポスターを同梱すると、アプリは TMDB などへ探しに行かない（鍵なしの端末でも表示できる）。

Wikipedia の画像は私的な利用の範囲で、自分の端末に置くだけにする。配る ZIP には入れない。

## 6. 取り込む

1. ファイルを端末に渡す（tailnet の preview で配ると、iPhone の Safari から「ファイル」に保存できる）。
2. 本棚: 設定 → バックアップと復元 → Openreads CSV をインポート。表紙を探すか聞かれたら「はい」。
3. 鑑賞記録: 鑑賞記録のタブ右上の取り込みボタン → ZIP を選ぶ → 確認画面でポスターと重複を見て確定。

## 対象を替えるとき

- 候補の出し方と JSON の埋め方だけを替える。たとえば homelab の中のサービスが持つ一覧（視聴履歴・ダウンロードの記録）から
  題名を引き、Wikidata で ID を付ければ、そのまま 3 段目の JSON になる。
- 種類が映画・ドラマ・アニメ以外なら `kind` を `other` にする。本棚に入れるものは ISBN が要る（無ければ題名だけでも入るが表紙は付かない）。
- 1 作品に「どこまで観たか」を持たせたいときは、`seasons.json` に退避した記録を `entries` の `part` として足す。
