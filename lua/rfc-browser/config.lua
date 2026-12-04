-- プラグイン全体の設定を管理するモジュール
local M = {}

-- デフォルト設定
M.defaults = {
    -- キャッシュ保存先（index.xml や本文をここに置く）
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- index.xml を再取得するまでの秒数（デフォルト7日）
    cache_ttl = 7 * 24 * 60 * 60,
    -- HTTPリクエストのタイムアウト秒
    request_timeout = 60,
    -- 本文の折り返し幅。nil ならウィンドウ幅に追従する
    text_width = nil,
    -- 最近開いたRFCとして保持する件数
    recent_limit = 10,
    -- 検索結果の最大件数
    search_limit = 30,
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
    -- 本文TXTの取得先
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
}

-- 現在有効な設定
M.options = vim.deepcopy(M.defaults)

-- setup() から呼ばれる設定のマージ
function M.setup(opts)
    M.options = vim.tbl_deep_extend("force", M.defaults, opts or {})
    return M.options
end

return M
