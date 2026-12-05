-- プラグイン全体の設定を管理するモジュール
local M = {}

-- デフォルト設定
M.defaults = {
    -- キャッシュ保存先（index.json や明示的に保存した本文をここに置く）
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- HTTPリクエストのタイムアウト秒
    request_timeout = 60,
    -- 本文の折り返し幅。nil ならウィンドウ幅に追従する
    text_width = nil,
    -- RFCBrowser全体をエディターの何％の大きさで表示するか
    window_percent = 100,
    -- 最近開いたRFCとして保持する件数
    recent_limit = 10,
    -- 検索結果の最大件数
    search_limit = 30,
    -- 同時に開けるRFCタブの最大数
    tab_limit = 10,
    -- ブックマーク・履歴の保存先。nil なら stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- status-of-memo / copyright などを表示するか
    show_boilerplate = false,
    -- RFC index の取得先
    index_url = "https://www.rfc-editor.org/rfc-index.xml",
    -- 本文XMLの取得先
    xml_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.xml"):format(number)
    end,
    -- 本文HTMLの取得先
    html_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.html"):format(number)
    end,
    -- 本文TXTの取得先
    txt_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.txt"):format(number)
    end,
    -- バッファローカルのキーマップ
    keymaps = {
        follow = {
            key = "<CR>",
            help = "follow link",
            prompt = "results",
            list = "open",
            toc = "jump",
        },
        -- キーマップのヘルプを開く
        help = { key = "g?", help = "help" },
        -- フィルターを開く
        filters = { key = "f", help = "filters" },
        -- 検索プロンプトへ
        search = { key = "s", help = "search" },
        -- ブックマーク一覧へ
        bookmarks = { key = "b", help = "bookmarks" },
        -- 最近開いたRFC一覧へ
        recent = { key = "r", help = "recent" },
        -- 検索入力を始める
        insert = { key = "i", help = "insert search" },
        insert_alt = { key = "a", help = "insert search" },
        next_section = { key = "]]", help = "next", pair = "prev_section" },
        prev_section = { key = "[[", help = "prev" },
        -- ウィンドウ移動
        next_window = { key = "<C-n>", help = "switch window", pair = "prev_window", body = "toc", toc = "body" },
        prev_window = { key = "<C-p>", help = "previous window", body = "toc", toc = "body" },
        -- ジャンプ履歴
        history_back = { key = "<C-o>", help = "back", pair = "history_forward" },
        history_forward = { key = "<C-i>", help = "forward" },
        -- トップページへ戻る
        home = { key = "gh", help = "home" },
        -- タブ操作
        tab_next = { key = "gt", help = "next tab", pair = "tab_prev" },
        tab_prev = { key = "gT", help = "prev tab" },
        tab_close = { key = "x", help = "close tab" },
        -- RFCBrowser全体を閉じる（タブ状態は保持）
        close_all = { key = "q", help = "close", pair = "close_all_alt" },
        close_all_alt = { key = "<C-c>", help = "close" },
        -- ブックマークの追加・削除
        bookmark = { key = "m", help = "bookmark", remove = "remove bookmark", add = "add bookmark" },
        -- 本文キャッシュの追加・削除（確認プロンプトあり）
        cache = { key = "C", help = "cache" },
    },
}

-- 現在有効な設定
M.options = vim.deepcopy(M.defaults)

-- setup() から呼ばれる設定のマージ
function M.setup(opts)
    M.options = vim.tbl_deep_extend("force", M.defaults, opts or {})
    return M.options
end

-- キーマップのキー文字列だけを取り出したテーブルを返す
function M.keys()
    local out = {}
    for name, value in pairs(M.options.keymaps) do
        out[name] = type(value) == "table" and value.key or value
    end
    return out
end

-- 1つのキーマップのキー文字列を返す
function M.key(name)
    local value = M.options.keymaps[name]
    if type(value) == "table" then
        return value.key
    end
    return value
end

-- 1つのキーマップの説明を返す
-- context に対応する説明があればそちらを優先する
function M.keymap_help(name, context)
    local value = M.options.keymaps[name]
    if type(value) ~= "table" then
        return nil
    end
    if context and value[context] then
        return value[context]
    end
    return value.help
end

-- ペアになる相手のキーマップ名を返す
function M.keymap_pair(name)
    local value = M.options.keymaps[name]
    if type(value) == "table" then
        return value.pair
    end
    return nil
end

-- vim.keymap.set 用の desc をまとめて作る
function M.descs(context)
    local out = {}
    for name in pairs(M.options.keymaps) do
        local help = M.keymap_help(name, context)
        out[name] = help and ("RFC: " .. help) or nil
    end
    return out
end

return M
