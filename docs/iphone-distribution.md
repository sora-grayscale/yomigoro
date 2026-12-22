# よみごろのiPhone配信

2026年12月16日時点。日本の一般ユーザーが初回からPCを使わず、継続して本棚を利用できることを前提に比較した。

| 方法 | 利用者の操作 | 開発者の負担と課題 |
| --- | --- | --- |
| [App Store](https://developer.apple.com/jp/programs/whats-included/) | iPhoneだけでインストール・更新できる | 無料アプリでも通常は年99米ドル相当。審査とライセンスの確認が必要 |
| [TestFlight](https://developer.apple.com/jp/help/app-store-connect/test-a-beta-version/testflight-overview/) | iPhoneで招待リンクから参加できる | Apple Developer Programの登録と継続的なビルド更新が必要。各ビルドの有効期間は90日 |
| [日本の代替マーケットプレイス](https://developer.apple.com/jp/support/app-distribution-in-japan/) | 対応するマーケットプレイスを導入する | Apple Developer Programと公証が前提。未署名のIPAを直接配布する方法とは異なる |
| [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) | 初回にPCが必要 | [既存の検討案](https://github.com/sora-grayscale/yomigoro/issues/31)。2026年12月22日から、リリースの公開時にGitHub Actionsの「Build iOS」が未署名のIPAと、SideStore・AltStoreのソース `sidestore.json` を作ってリリースに添付する。ソースを一度登録すれば、以後の更新はiPhoneだけで行える（[README](../README.md#iphone)） |
| [SafariのWebアプリ](https://support.apple.com/ja-jp/guide/iphone/iphea86e5236/ios) | URLを開き、共有メニューからホーム画面に追加できる | Appleの年間登録料は不要。別途Web対応とHTTPSでの公開が必要。運用費はホスティングや検索中継の有無による |

Appleの[登録料免除](https://developer.apple.com/jp/help/account/membership/fee-waivers/)には組織の条件がある。個人の無料OSSという理由だけでは対象にならない。

## 配信前に確認すること

- ネイティブ版は[GPL v2](../LICENSE)を適用している。App Storeの利用条件と再配布の権利が衝突した[過去の事例](https://lwn.net/Articles/391423/)がある。現行の契約条件と、このフォークに対して権利者が許諾している範囲を、参加費の支払い前に確認する。
- [Web版の試作](../shelfweb/README.md)では、Goで現行のバックアップを開き、端末内で検索できる。既存のモバイル版はFlutterとSQLiteを維持する。Webで本を追加してページを記録できる。Chromiumで書き出したサンプルをモバイル版の復元処理に通すテストは `test/ui/web_backup_test.dart` にある。
- ネイティブ版はiPhoneでも「ファイル」アプリや共有メニューから `.orcard` を開いて友達のカードを取り込める（`ios/Runner/SceneDelegate.swift`）。Amazonアプリなどから本のページを共有して追加する機能は共有拡張（Share Extension）が要るため、iPhoneにはない。
- iPhone実機ではSafariとホーム画面からの起動を分けて検証する。オフラインで再起動した後のデータ保持、検索先がブラウザからの通信を許可するか、書き出した本棚を別の環境で復元できるかを確認する。検索語を外部の中継サーバーに送る設計は別途検討する。

## アカウントなしで始める案

初期版では、ひとつの端末のひとつの保存領域を本棚とする。ユーザー登録、ログイン、サービス側の蔵書DBは設けず、HTTPSで配信する静的ファイルと、ブラウザ内の[IndexedDB](https://developer.mozilla.org/ja/docs/Web/API/IndexedDB_API)を使う。書籍、日別ログ、メモは本のIDで関連付ける。表紙やメモはバックアップ内に保持する。

[WebKitのストレージポリシー](https://webkit.org/blog/14403/updates-to-storage-policy/)に従い、永続化の可否を確認して容量不足や保存失敗を利用者に伝える。永続化が許可されても、端末紛失や手動削除には備えが要る。別の端末で自動的に同じ本棚が開くとは限らない。

機種変更には現行のバックアップを使う方針。書誌レコードの区切り処理は `lib/core/helpers/backup/book_records.dart` に分離した。Web版では保存前に本棚を確認でき、編集時に前回分を残す。自動同期を追加する場合は、本棚の所有確認、同期用の保存先、同じ本を別々に編集したときの解決方法を設計する。
