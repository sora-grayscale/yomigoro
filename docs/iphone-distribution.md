# よみごろのiPhone配信

2026年12月16日時点。日本の一般ユーザーが初回からPCを使わず、継続して本棚を利用できることを前提に比較した。

| 方法 | 利用者の操作 | 開発者の負担と課題 |
| --- | --- | --- |
| [App Store](https://developer.apple.com/jp/programs/whats-included/) | iPhoneだけでインストール・更新できる | 無料アプリでも通常は年99米ドル相当。審査とライセンスの確認が必要 |
| [TestFlight](https://developer.apple.com/jp/help/app-store-connect/test-a-beta-version/testflight-overview/) | iPhoneで招待リンクから参加できる | Apple Developer Programの登録と継続的なビルド更新が必要。各ビルドの有効期間は90日 |
| [日本の代替マーケットプレイス](https://developer.apple.com/jp/support/app-distribution-in-japan/) | 対応するマーケットプレイスを導入する | Apple Developer Programと公証が前提。未署名のIPAを直接配布する方法とは異なる |
| [SideStore](https://docs.sidestore.io/docs/installation/prerequisites) | 初回にPCが必要 | [既存の検討案](https://github.com/sora-grayscale/yomigoro/issues/31)。現在のCI成果物は未署名のIPA |
| [SafariのWebアプリ](https://support.apple.com/ja-jp/guide/iphone/iphea86e5236/ios) | URLを開き、共有メニューからホーム画面に追加できる | Appleの年間登録料は不要。別途Web対応とHTTPSでの公開が必要。運用費はホスティングや検索中継の有無による |

Appleの[登録料免除](https://developer.apple.com/jp/help/account/membership/fee-waivers/)には組織の条件がある。個人の無料OSSという理由だけでは対象にならない。

## 配信前に確認すること

- ネイティブ版は[GPL v2](../LICENSE)を適用している。App Storeの利用条件と再配布の権利が衝突した[過去の事例](https://lwn.net/Articles/391423/)がある。現行の契約条件と、このフォークに対して権利者が許諾している範囲を、参加費の支払い前に確認する。
- Web版は未実装。現行の起動処理は `dart:io`、本棚は端末のSQLite、表紙はファイルに依存する。最初の試作では書名検索、積読への追加、ページ記録、バックアップの書き出しと復元に絞る。
- iPhone実機ではSafariとホーム画面からの起動を分けて検証する。オフラインで再起動した後のデータ保持、検索先がブラウザからの通信を許可するか、書き出した本棚を別の環境で復元できるかを確認する。検索語を外部の中継サーバーに送る設計は別途検討する。
