# 概要

RFC を読むための Neovim プラグイン。
Neovim 上で RFC を検索・閲覧・ブックマークできるターミナル版 RFC エディターを目指している。

現在は「特定の RFC を読む」機能を実装している。

- 本文 XML（xml2rfc v3）があれば構造を活かして整形表示
- XML がなければ HTML、HTML も使えなければプレーンテキスト版にフォールバック
- ブラウザ風のフローティングウィンドウに本文と目次を並べて表示
- ブラウザ風タブで複数のRFCを同時に開ける
- 目次、セクションジャンプ、参照リンク
- index は ETag で更新を確認し、通信できなければキャッシュへフォールバック
- 本文は `C` キーで明示的にキャッシュできる（初期状態では自動保存しない）

# 必要環境

- Neovim 0.10 以上
- `curl`

# 使い方

```vim
:RFCBrowser          " トップページ（検索・ブックマーク・最近開いたRFC）
:RFCBrowser home     " トップページ
:RFCBrowser 9110     " RFCを新しいタブで開く（既に開いていれば切り替え）
:RFCBrowser RFC9110
:RFCBrowser 2119 txt
:RFCBrowser 2119 html
```

## トップページ

`:RFCBrowser` を引数なしで実行すると、ブラウザ風のトップページを開く。

左側が検索ゾーン、右側がブックマークと最近開いた RFC のゾーンになっている。

- 検索プロンプト（1行入力・枠線付き）
- 検索結果（入力に合わせてリアルタイムに絞り込み）
- ブックマーク（枠線付き）
- 最近開いた RFC（枠線付き）

キーマップはこちら。

| キー | 動作 |
| --- | --- |
| `Tab` / `<S-Tab>` | 次のウィンドウ / 前のウィンドウへ移動 |
| `s` | 検索プロンプトへ移動 |
| `<CR>` | 検索プロンプトでは検索結果へ移動、一覧では選択中の RFC を開く |
| `b` | ブックマークへ移動 |
| `r` | 最近開いた RFC へ移動 |
| `m` | 最近開いた RFC ではブックマークへ追加、ブックマークでは削除 |
| `gt` / `gT` | 次のタブ / 前のタブへ移動 |
| `q` | すべてのウィンドウを閉じる |

`q` で閉じてもタブ状態は保持されるので、もう一度 `:RFCBrowser` を実行すると前の状態に復帰するよ。

検索プロンプトに入力すると、検索結果がリアルタイムで更新される。

## RFC 本文のキーマップ

本文ウィンドウ内で有効。

| キー | 動作 |
| --- | --- |
| `<CR>` | カーソル下のリンクへジャンプ |
| `]]` | 次のセクション |
| `[[` | 前のセクション |
| `Tab` / `gO` | 目次ウィンドウへフォーカス |
| `m` | ブックマークの追加・削除 |
| `C` | 本文キャッシュの追加・削除（確認プロンプトあり） |
| `gt` / `gT` | 次のタブ / 前のタブへ移動 |
| `gh` | トップページへ戻る |
| `q` | 現在のタブを閉じる |

目次ウィンドウ内で有効。

| キー | 動作 |
| --- | --- |
| `<CR>` | 選択中のセクションへジャンプ |
| `gt` / `gT` | 次のタブ / 前のタブへ移動 |
| `gh` | トップページへ戻る |
| `q` | 現在のタブを閉じる |
| `Tab` / `<Esc>` / `gO` | 本文へ戻る |

# 設定

```lua
require("rfc-browser").setup({
    -- キャッシュ保存先
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- HTTP タイムアウト（秒）
    request_timeout = 60,
    -- 本文の折り返し幅。nil ならウィンドウ幅に追従
    -- 指定した幅が画面に収まらない場合は目次を隠して本文を優先する
    text_width = nil,
    -- 最近開いたRFCとして保持する件数
    recent_limit = 10,
    -- 検索結果の最大件数
    search_limit = 30,
    -- 同時に開けるRFCタブの最大数
    tab_limit = 10,
    -- ブックマーク・履歴の保存先。nil なら stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- status-of-memo / copyright を表示するか
    show_boilerplate = false,
    -- 取得先
    index_url = "https://www.rfc-editor.org/rfc-index.xml",
    xml_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.xml"):format(number)
    end,
    html_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.html"):format(number)
    end,
    txt_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.txt"):format(number)
    end,
    -- バッファローカルのキーマップ
    keymaps = {
        follow = "<CR>",
        next_section = "]]",
        prev_section = "[[",
        toc = "gO",
        -- トップページへ戻る
        home = "gh",
        -- タブ操作
        tab_next = "gt",
        tab_prev = "gT",
        tab_close = "q",
        -- ブックマークの追加・削除
        bookmark = "m",
        -- 本文キャッシュの追加・削除（確認プロンプトあり）
        cache = "C",
    },
})
```

# 本文フォーマット

XML はセクション・参照・図表の情報が HTML より豊富なので、`xml -> html -> txt` の順でフォールバックする。
HTML が `<pre>` だけの HTML 化テキストの場合は、HTML ソースのままテキストとして表示する。
HTML が取得できない、または中身がない場合に TXT を使う。
index は引き続き XML を情報源にする。

# RFC 情報源

- index

    <https://www.rfc-editor.org/rfc-index.xml>

- 本文

    <https://www.rfc-editor.org/rfc/rfc9110.xml>
    <https://www.rfc-editor.org/rfc/rfc9110.html>
    <https://www.rfc-editor.org/rfc/rfc9110.txt>

# 設計

## UI

Neovim Buffer / Window / Keymap / Highlight

- トップページ（検索・ブックマーク・閲覧履歴）をフローティング表示
- 検索プロンプトと検索結果、ブックマーク、最近開いた RFC をそれぞれ独立したウィンドウで表示
- 最上部にブラウザ風のタブバーを表示
- RFCBrowser のウィンドウ下部にキーヘルプを常時表示
- 本文と目次をフローティングウィンドウで横に並べて表示（枠は接する）
- 画面幅が狭いときは目次を隠して本文を優先
- 本文のカーソル位置に合わせて目次の現在位置を追従
- extmark で見出し・強調・リンクを装飾
- リンク情報は Lua 側で保持し、`<CR>` でジャンプ

## Reader

RFC 表示・目次・参照

- XML / HTML 本文を AST に変換してから描画
- 段落はウィンドウ幅で折り返し
- 図（artwork）と表は折り返さずに保持
- `xref` はセクション番号や参考文献ラベルに解決

## Core

RFC 取得・XML / HTML 解析・データ変換

- `lua/rfc-browser/xml/parser.lua`: 依存なしの XML パーサ
- `lua/rfc-browser/render/ast.lua`: xml2rfc v3 の AST 変換
- `lua/rfc-browser/html/ast.lua`: RFC HTML の AST 変換
- `lua/rfc-browser/render/text.lua`: テキスト行 + extmark の生成
- `lua/rfc-browser/render/txt.lua`: プレーンテキスト RFC の整形

## Storage / Network

ローカルキャッシュ・インデックス・HTTP 通信

- `stdpath("cache")/rfc-browser/` に `index.json` と本文キャッシュを保存
- index は初回だけ取得し、以降は ETag を比較して変更があれば取り直す
- 通信に失敗したときはキャッシュへフォールバックする
- 本文は `C` キーで明示的にキャッシュしたものだけを保存し、通常の取得では保存しない
- ブックマークと閲覧履歴は `stdpath("data")/rfc-browser/state.json` に保存
- 通信には `curl` を使用

# 開発

```sh
make run   # ローカルのコードで Neovim を起動
make test  # 依存なしのテスト
```

# 今後

- 全文検索
- ブックマークの並び替え・タグ付け
- 参照の逆引き
