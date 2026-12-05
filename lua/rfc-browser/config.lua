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
        follow = "<CR>",
        -- キーマップのヘルプを開く
        help = "g?",
        -- フィルターを開く
        filters = "f",
        next_section = "]]",
        prev_section = "[[",
        -- ウィンドウ移動
        next_window = "<C-n>",
        prev_window = "<C-p>",
        -- ジャンプ履歴
        history_back = "<C-o>",
        history_forward = "<C-i>",
        -- トップページへ戻る
        home = "gh",
        -- タブ操作
        tab_next = "gt",
        tab_prev = "gT",
        tab_close = "x",
        -- RFCBrowser全体を閉じる（タブ状態は保持）
        close_all = "q",
        close_all_alt = "<C-c>",
        -- ブックマークの追加・削除
        bookmark = "m",
        -- 本文キャッシュの追加・削除（確認プロンプトあり）
        cache = "C",
    },
}

-- 現在有効な設定
M.options = vim.deepcopy(M.defaults)

-- setup() から呼ばれる設定のマージ
function M.setup(opts)
    M.options = vim.tbl_deep_extend("force", M.defaults, opts or {})
    return M.options
end

return M
