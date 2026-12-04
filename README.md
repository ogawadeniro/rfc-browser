# 概要

RFC を読むための Neovim プラグイン。

ブラウザのように RFC を検索・閲覧・ブックマークできて、複数の RFC をタブで同時に開けるターミナル版 RFC リーダーを目指しているよ。

## 主な機能

- トップページで RFC を検索（番号・タイトル）
- ブックマークと最近開いた RFC を表示
- ブラウザ風タブで複数の RFC を同時に開ける
- 本文と目次をフローティングウィンドウで横に並べて表示
- 画面幅が狭いときは目次を隠して本文を優先
- XML → HTML → TXT の順で本文をフォールバック
- 目次、セクションジャンプ、参照リンク
- BCP 14 キーワード（MUST / SHOULD / MAY など）をハイライト
- RFC 参照や Section / Appendix / Table / Figure 参照をハイライト
- index は ETag で更新確認し、通信できなければキャッシュへフォールバック
- 本文は `C` キーで明示的にキャッシュできる（通常は自動保存しない）

# 必要環境

- Neovim 0.10 以上
- `curl`

# 使い方

```vim
:RFCBrowser          " トップページを開く
:RFCBrowser home     " トップページを開く
:RFCBrowser 9110     " RFC 9110 を新しいタブで開く
:RFCBrowser RFC9110  " 同上
:RFCBrowser 2119 txt " TXT を明示して開く
:RFCBrowser 2119 html " HTML を明示して開く
:RFCBrowser refresh  " 現在のタブを再描画する
```

同じ RFC がすでにタブで開いている場合は、新しいタブを増やさず既存タブへ切り替わるよ。

# トップページ

`:RFCBrowser` を引数なしで実行すると、ブラウザ風のトップページを開くよ。

左側が検索ゾーン、右側がブックマークと最近開いた RFC のゾーンになっているよ。

```
 Home   9110   8446
╭────────────────────────────────╮╭──────── ブックマーク ────────╮
│ 検索                           ││                              │
╰────────────────────────────────╯│                              │
╭────────── 検索結果 ────────────╮│                              │
│                                │╰──────────────────────────────╯
│                                │╭─────── 最近開いたRFC ───────╮
│                                ││                              │
╰────────────────────────────────╯╰──────────────────────────────╯
 <CR> 結果へ  Tab 次へ  gt/gT タブ  q 全閉じ
```

## できること

- 検索プロンプトに入力すると、検索結果がリアルタイムに絞り込まれる
- RFC 番号の完全一致・前方一致で検索
- タイトルの単語一致で検索
- 最近開いた RFC から `m` でブックマークへ追加
- ブックマークから `m` で削除

## キーマップ

| キー | 動作 |
| --- | --- |
| `Tab` / `<S-Tab>` | 次 / 前のウィンドウへ移動 |
| `s` | 検索プロンプトへ移動 |
| `<CR>` | 検索プロンプトでは検索結果へ、一覧では選択中の RFC を開く |
| `b` | ブックマークへ移動 |
| `r` | 最近開いた RFC へ移動 |
| `m` | 最近開いた RFC では追加、ブックマークでは削除 |
| `gt` / `gT` | 次 / 前のタブへ移動 |
| `q` | すべてのウィンドウを閉じる |

`q` で閉じてもタブ状態は保持されるよ。もう一度 `:RFCBrowser` を実行すると、閉じる前のタブ状態に復帰する。

タブ状態は Neovim を終了するまで保持される（セッションをまたいだ永続化はしない）よ。

# タブ

複数の RFC をブラウザ風のタブで同時に開けるよ。

- タブバーは RFCBrowser の最上部に表示
- アクティブタブは枠線色の背景、非アクティブタブは別の背景色
- 同じ RFC を開こうとしたら既存タブへ切り替え
- RFC タブの最大数は `tab_limit`（デフォルト 10）
- 上限を超えた場合は、アクティブでないタブのうち最後に使っていないものを閉じる

## キーマップ

| キー | 動作 |
| --- | --- |
| `gt` | 次のタブ |
| `gT` | 前のタブ |
| `q` | 現在の RFC タブを閉じる |
| `gh` | Home タブへ |

Home タブで `q` を押した場合は、すべてのウィンドウを閉じて元の Neovim ウィンドウへ戻るよ。

# RFC 本文

本文と目次をフローティングウィンドウで横に並べて表示するよ。画面幅が狭いときは目次を隠して本文を優先する。

本文ウィンドウのタイトルには、取得元フォーマットが表示されるよ。

```
RFC 9110 · HTTP Semantics  [XML]
RFC 9110 · HTTP Semantics  [HTML] [cache]
```

## キーマップ（本文）

| キー | 動作 |
| --- | --- |
| `<CR>` | カーソル下のリンクへジャンプ |
| `]]` | 次のセクション |
| `[[` | 前のセクション |
| `Tab` / `gO` | 目次ウィンドウへフォーカス |
| `m` | ブックマークの追加・削除 |
| `C` | 本文キャッシュの追加・削除（確認あり） |
| `gt` / `gT` | 次 / 前のタブへ移動 |
| `gh` | Home タブへ |
| `q` | 現在のタブを閉じる |

## キーマップ（目次）

| キー | 動作 |
| --- | --- |
| `<CR>` | 選択中のセクションへジャンプ |
| `Tab` / `<Esc>` / `gO` | 本文へ戻る |
| `gt` / `gT` | 次 / 前のタブへ移動 |
| `gh` | Home タブへ |
| `q` | 現在のタブを閉じる |

## リンクとハイライト

- `<CR>` で飛べるリンクにはリンク色を付ける
- BCP 14（RFC 2119 / RFC 8174）のキーワードをハイライト
  - `MUST` `MUST NOT` `REQUIRED` `SHALL` `SHALL NOT`
  - `SHOULD` `SHOULD NOT` `RECOMMENDED` `NOT RECOMMENDED`
  - `MAY` `OPTIONAL`
- すべて大文字のときだけ対象（小文字の `must` は対象外）
- RFC 参照やセクション参照もハイライト
  - `[RFC2119]` `[BCP14]`
  - `RFC 2119` `BCP 14`
  - `Section 5.2` `§5.2`
  - `Appendix A` `Table 1` `Figure 1`
- コードや artwork の中はキーワードハイライトの対象外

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
    -- 最近開いた RFC として保持する件数
    recent_limit = 10,
    -- 検索結果の最大件数
    search_limit = 30,
    -- 同時に開ける RFC タブの最大数
    tab_limit = 10,
    -- ブックマーク・履歴の保存先。nil なら stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- status-of-memo / copyright などを表示するか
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
        -- Home タブへ戻る
        home = "gh",
        -- タブ操作
        tab_next = "gt",
        tab_prev = "gT",
        tab_close = "q",
        -- ブックマークの追加・削除
        bookmark = "m",
        -- 本文キャッシュの追加・削除（確認あり）
        cache = "C",
    },
})
```

# 本文フォーマット

XML はセクション・参照・図表の情報が HTML より豊富なので、`xml -> html -> txt` の順でフォールバックするよ。

- XML がある RFC は XML を使う
- XML が使えなければ HTML を使う
- HTML が `<pre>` だけの HTML 化テキストの場合は、HTML ソースのままテキストとして表示する
- HTML が取得できない、または中身がない場合は TXT を使う
- index は引き続き XML を情報源にする

# キャッシュと通信

## index

- `stdpath("cache")/rfc-browser/index.json` に解析済み index を保存
- セッション初回に ETag で更新確認
- 変更がなければ index を再取得しない
- 通信に失敗した場合はキャッシュへフォールバック

## 本文

- 通常の取得では本文を自動保存しない
- `C` キーで明示的にキャッシュしたものだけを保存
- キャッシュ済みの本文は通信せずに使う
- キャッシュから読んだ場合はタイトルに `[cache]` を表示

保存先は以下。

```
stdpath("cache")/rfc-browser/
  index.json
  xml/rfc9110.xml
  html/rfc783.html
  txt/rfc2119.txt
```

ブックマークと閲覧履歴はキャッシュではなく、ここに保存するよ。

```
stdpath("data")/rfc-browser/state.json
```

通信には `curl` を使用する。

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
- extmark で見出し・強調・リンク・要求キーワードを装飾
- リンク情報は Lua 側で保持し、`<CR>` でジャンプ

## Reader

RFC 表示・目次・参照

- XML / HTML 本文を AST に変換してから描画
- TXT は行ベースで整形
- 段落はウィンドウ幅で折り返し
- 図（artwork）と表は折り返さずに保持
- `xref` はセクション番号や参考文献ラベルに解決

## Core

RFC 取得・XML / HTML 解析・データ変換

- `lua/rfc-browser/core/fetch.lua`: curl による HTTP 取得
- `lua/rfc-browser/core/cache.lua`: キャッシュの読み書き
- `lua/rfc-browser/core/index.lua`: index の取得・ETag 更新確認・検索
- `lua/rfc-browser/core/rfc.lua`: 本文取得と XML → HTML → TXT フォールバック
- `lua/rfc-browser/core/store.lua`: ブックマーク・閲覧履歴
- `lua/rfc-browser/xml/parser.lua`: 依存なしの XML パーサ
- `lua/rfc-browser/render/ast.lua`: xml2rfc v3 の AST 変換
- `lua/rfc-browser/html/ast.lua`: RFC HTML の AST 変換
- `lua/rfc-browser/render/text.lua`: テキスト行 + extmark の生成
- `lua/rfc-browser/render/txt.lua`: プレーンテキスト RFC の整形
- `lua/rfc-browser/render/highlight.lua`: BCP 14 キーワードと参照のハイライト

## UI モジュール

- `lua/rfc-browser/ui/tabs.lua`: タブ管理・復帰
- `lua/rfc-browser/ui/tabbar.lua`: タブバー描画
- `lua/rfc-browser/ui/home.lua`: トップページ
- `lua/rfc-browser/ui/viewer.lua`: 本文＋目次
- `lua/rfc-browser/ui/actions.lua`: ジャンプ・ブックマーク・キャッシュ操作
- `lua/rfc-browser/ui/footer.lua`: キーヘルプ

# 開発

```sh
make run   # ローカルのコードで Neovim を起動
make test  # 依存なしのテスト
```

テストは `nvim --headless -l` で実行する。ネットワークに依存しないよう、HTTP や index はスタブ・フィクスチャを使っているよ。

# 今後

- 全文検索
- ブックマークの並び替え・タグ付け
- 参照の逆引き
