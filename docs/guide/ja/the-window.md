<!-- keywords: ウインドウ, ツールバー, サイドバー, タブ, 画面, インターフェイス, 添付ファイル, window, toolbar, toolbars, sidebar, tabs, start screen, interface, controls, attachments, ステータスバー, Inspector, status bar, page indicator -->
<!-- source: a5880cff677d -->

# VectorPDF のウインドウ

VectorPDF の各ウインドウには、ツールバー、サイドバー、書類本体があります。1 つのウインドウに複数の書類を[タブ](tabs-and-windows.md)として開くこともできます。

## ツールバー

| コントロール | 機能 |
| --- | --- |
| 書類のタイトル | 書類の名前を表示します。右クリックすると Favorites と Tab Groups のコマンドが表示されます。 |
| Zoom | − と + のボタンで表示倍率を段階的に変更します。パーセント表示をクリックすると値を入力できます。 |
| Rotate Left と Rotate Right | 表示を回転します。保存される PDF は変更されません。 |
| Two-Page Mode | 開いた本のようにページを左右に並べて表示します。 |
| Horizontal Scrolling | ウインドウに収まるだけのページを左から右に並べて表示します。 |
| Markup Toolbar | [マークアップツール](text-markup.md)を表示します。 |
| Measurement Toolbar | [測定ツール](measure.md)を表示します。 |
| Page | 矢印で 1 ページずつ移動します。ページ番号をクリックすると、移動先のページを入力できます。 |

これらのコントロールについて詳しくは、[拡大/縮小、回転、ページレイアウト](zoom-and-layout.md)を参照してください。

## サイドバー

サイドバー上部のタブで、次の表示を切り替えます:

- **Outline & Thumbnails:** [目次、または各ページのサムネール](outline-and-thumbnails.md)。
- **Search:** [現在の書類の検索結果](search.md)。Search をウインドウの右側に移動して、[アウトラインの横](search.md#see-results-beside-the-outline)に表示することもできます。ウインドウのすべてのタブを検索するには、⇧⌘F を押します。[ウインドウ内のすべてのタブを検索する](search.md#search-all-the-tabs-in-a-window)を参照してください。
- **Anchors:** [保存した場所](anchors.md)。
- **Document:** 書類のページ以外の内容です。[レイヤー](layers.md)、[添付ファイル](attachments.md)、[デジタル署名](digital-signatures.md)、および設定でオンにした場合は[フォームフィールド、リンク、移動先](document-tab.md)。何を表示するかはタブ上部のメニューから選択します。このタブは、書類にこれらのいずれかがある場合にのみ表示されます。
- **Comments:** [すべての注釈と、その返信およびステータス](draw-and-notes.md#see-all-annotations)。
- **Ask About This Document:** [Agent](agent.md)。このタブは macOS 26 以降で表示されます。ただし、Settings で [Use Agent](settings.md) をオフにした場合は表示されません。

ツールバーのサイドバーボタンを使って、サイドバーを表示または非表示にします。VectorPDF は、書類ごとにサイドバーを表示したか非表示にしたかを記憶します。書類を初めて開くと、書類が 1 ページまたは 2 ページだけで、サイドバーに表示するもの（アウトライン、レイヤー、注釈、添付ファイル）がない場合を除き、サイドバーが表示されます。添付ファイルやレイヤーのある短い書類はそれらを表示した Document タブで開き、注釈のある短い書類は Comments タブで開きます。

## 追加のツールバー

必要に応じて、3 つのツールバーがメインのツールバーの下に表示されます。View メニューから選択します:

- **Markup** (⇧⌘A) には[注釈ツール](text-markup.md)があります。
- **Measurement** (⇧⌘M) には[測定ツール](measure.md)があります。
- **Redact** (⌥⌘R) には[墨消しツール](redact.md)があります。

View メニューでは、ページの下のステータスバー、ルーラー、グリッド、ページ横の Inspector、隅のナビゲータも表示できます。[ルーラー、ステータスバー、Inspector](rulers-and-inspector.md)を参照してください。

## 右クリックメニュー

多くのコマンドは、書類、サイドバー、ツールバーを右クリックまたは Control キーを押しながらクリックして表示されるメニューからも使用できます。[右クリックメニュー](right-click-menus.md)を参照してください。

## ページインジケータ

ページを移動すると、前後のページに移動する矢印付きの小さなページインジケータが書類の上に一時的に表示されます。Measurement ツールバーの表示中は、そのページの図面の縮尺も表示されます。

## Start 画面

空のウインドウやタブには Start 画面が表示され、ドロップゾーンのほか、Tab Groups、Favorites、Recent Documents が並びます。行をクリックすると開きます。行にポインタを合わせて ••• ボタンをクリックするか行を右クリックすると、新しいタブやウインドウで開く、Finder に表示する、削除するなどの操作を行えます。

Start 画面に表示されるのは、Tab Groups が最大 3 件、Favorites が最大 5 件です。すべての項目は Favorites メニューで確認できます。
