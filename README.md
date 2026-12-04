# 概要

RFC を読むための Neovim プラグイン。
Neovim 上で RFC を検索・閲覧・ブックマークできるターミナル版 RFC エディターを目指している。

現在は「特定の RFC を読む」機能を実装している。

- 本文 XML（xml2rfc v3）があれば構造を活かして整形表示
- XML がなければプレーンテキスト版にフォールバック
- ブラウザ風のフローティングウィンドウに本文と目次を並べて表示
- 目次、セクションジャンプ、参照リンク
- ローカルキャッシュによるオフライン閲覧

# 必要環境

- Neovim 0.10 以上
- `curl`

# 使い方

```vim
:RFCBrowser          " トップページ（検索・ブックマーク・最近開いたRFC）
:RFCBrowser home     " トップページ
:RFCBrowser 9110     " RFCを直接開く
:RFCBrowser RFC9110
:RFCBrowser 2119 txt
```

## トップページ

`:RFCBrowser` を引数なしで実行すると、ブラウザ風のトップページを開く。

- 検索プロンプト（RFC 番号・タイトルで検索）
- ブックマーク
- 最近開いた RFC

キーマップはこちら。

| キー | 動作 |
| --- | --- |
| `/` / `s` | 検索プロンプトを開く |
| `<CR>` | 選択中の RFC を開く（検索行では検索を開く） |
| `q` / `<Esc>` | 閉じる（検索結果ではトップへ戻る） |

## RFC 本文のキーマップ

本文ウィンドウ内で有効。

| キー | 動作 |
| --- | --- |
| `<CR>` | カーソル下のリンクへジャンプ |
| `]]` | 次のセクション |
| `[[` | 前のセクション |
| `gO` | 目次ウィンドウへフォーカス |
| `m` | ブックマークの追加・削除 |
| `gh` | トップページへ戻る |
| `q` | 本文と目次を閉じる |

目次ウィンドウ内で有効。

| キー | 動作 |
| --- | --- |
| `<CR>` | 選択中のセクションへジャンプ |
| `q` / `<Esc>` / `gO` | 本文へ戻る |

# 設定

```lua
require("rfc-browser").setup({
    -- キャッシュ保存先
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- index.xml を再取得する間隔（秒）
    cache_ttl = 7 * 24 * 60 * 60,
    -- HTTP タイムアウト（秒）
    request_timeout = 60,
    -- 本文の折り返し幅。nil ならウィンドウ幅に追従
    -- 指定した幅が画面に収まらない場合は目次を隠して本文を優先する
    text_width = nil,
    -- 最近開いたRFCとして保持する件数
    recent_limit = 10,
    -- 検索結果の最大件数
    search_limit = 30,
    -- ブックマーク・履歴の保存先。nil なら stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- status-of-memo / copyright を表示するか
    show_boilerplate = false,
    -- 取得先
    index_url = "https://www.rfc-editor.org/rfc-index.xml",
    xml_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.xml"):format(number)
    end,
    txt_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.txt"):format(number)
    end,
    -- バッファローカルのキーマップ
    keymaps = {
        close = "q",
        follow = "<CR>",
        next_section = "]]",
        prev_section = "[[",
        toc = "gO",
        -- トップページへ戻る
        home = "gh",
        -- ブックマークの追加・削除
        bookmark = "m",
    },
})
```

# RFC 情報源

- index

    <https://www.rfc-editor.org/rfc-index.xml>

- 本文

    <https://www.rfc-editor.org/rfc/rfc9110.xml>
    <https://www.rfc-editor.org/rfc/rfc9110.txt>

# 設計

## UI

Neovim Buffer / Window / Keymap / Highlight

- トップページ（検索・ブックマーク・閲覧履歴）をフローティング表示
- 本文と目次をフローティングウィンドウで横に並べて表示（枠は接する）
- 画面幅が狭いときは目次を隠して本文を優先
- 本文のカーソル位置に合わせて目次の現在位置を追従
- extmark で見出し・強調・リンクを装飾
- リンク情報は Lua 側で保持し、`<CR>` でジャンプ

## Reader

RFC 表示・目次・参照

- XML 本文を AST に変換してから描画
- 段落はウィンドウ幅で折り返し
- 図（artwork）と表は折り返さずに保持
- `xref` はセクション番号や参考文献ラベルに解決

## Core

RFC 取得・XML 解析・データ変換

- `lua/rfc-browser/xml/parser.lua`: 依存なしの XML パーサ
- `lua/rfc-browser/render/ast.lua`: xml2rfc v3 の AST 変換
- `lua/rfc-browser/render/text.lua`: テキスト行 + extmark の生成
- `lua/rfc-browser/render/txt.lua`: プレーンテキスト RFC の整形

## Storage / Network

ローカルキャッシュ・インデックス・HTTP 通信

- `stdpath("cache")/rfc-browser/` に index と本文を保存
- index は `index.json` に解析済みの形でキャッシュ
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
