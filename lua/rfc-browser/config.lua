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
            desc = "RFC: Follow link",
            prompt = { help = "results", desc = "RFC: Go to search results" },
            list = { help = "open", desc = "RFC: Open selected RFC" },
            toc = { help = "jump", desc = "RFC: Jump to section" },
        },
        -- キーマップのヘルプを開く
        help = { key = "g?", help = "help", desc = "RFC: Keymap help" },
        -- フィルターを開く
        filters = { key = "f", help = "filters", desc = "RFC: Filter by status" },
        -- 検索プロンプトへ
        search = {
            key = "s",
            help = "search",
            desc = "RFC: Goto the search prompt",
            prompt = { desc = "RFC: Search prompt" },
        },
        -- ブックマーク一覧へ
        bookmarks = { key = "b", help = "bookmarks", desc = "RFC: Go to the bookmark window" },
        -- 最近開いたRFC一覧へ
        recent = { key = "r", help = "recent", desc = "RFC: Go to the recent RFCs window" },
        -- 検索入力を始める
        insert = { key = "i", help = "insert search", desc = "RFC: Insert search text" },
        insert_alt = { key = "a", help = "insert search", desc = "RFC: Insert search text" },
        next_section = { key = "]]", help = "next", desc = "RFC: Next section", pair = "prev_section" },
        prev_section = { key = "[[", help = "prev", desc = "RFC: Previous section" },
        -- ウィンドウ移動
        next_window = {
            key = "<Tab>",
            help = "switch window",
            desc = "RFC: Next window",
            pair = "prev_window",
            body = { help = "toc", desc = "RFC: Table of contents" },
            toc = { help = "body", desc = "RFC: Back to body" },
        },
        prev_window = {
            key = "<S-Tab>",
            help = "switch window",
            desc = "RFC: Previous window",
            body = { help = "toc", desc = "RFC: Table of contents" },
            toc = { help = "body", desc = "RFC: Back to body" },
        },
        -- ジャンプ履歴
        history_back = { key = "<C-b>", help = "back", desc = "RFC: Jump back", pair = "history_forward" },
        history_forward = { key = "<C-f>", help = "forward", desc = "RFC: Jump forward" },
        -- トップページへ戻る
        home = { key = "gh", help = "home", desc = "RFC: Go to Home tab" },
        -- タブ操作
        tab_next = { key = "gt", help = "next tab", desc = "RFC: Next tab", pair = "tab_prev" },
        tab_prev = { key = "gT", help = "prev tab", desc = "RFC: Previous tab" },
        tab_close = { key = "x", help = "close tab", desc = "RFC: Close tab" },
        -- RFCBrowser全体を閉じる（タブ状態は保持）
        close_all = { key = "q", help = "close", desc = "RFC: Close all windows", pair = "close_all_alt" },
        close_all_alt = { key = "<C-c>", help = "close", desc = "RFC: Close all windows" },
        -- ブックマークの追加・削除
        bookmark = {
            key = "m",
            help = "bookmark",
            desc = "RFC: Toggle bookmark",
            remove = { help = "remove bookmark", desc = "RFC: Remove bookmark" },
            add = { help = "add bookmark", desc = "RFC: Add bookmark" },
        },
        -- 本文キャッシュの追加・削除（確認プロンプトあり）
        cache = { key = "C", help = "cache", desc = "RFC: Toggle body cache" },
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
    local ctx = context and value[context]
    if type(ctx) == "table" and ctx.help then
        return ctx.help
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
    for name, value in pairs(M.options.keymaps) do
        if type(value) == "table" then
            local ctx = context and value[context]
            if type(ctx) == "table" and ctx.desc then
                out[name] = ctx.desc
            else
                out[name] = value.desc
            end
        end
    end
    return out
end

return M
