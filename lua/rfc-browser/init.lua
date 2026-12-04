-- プラグインの公開API
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local rfc = require("rfc-browser.core.rfc")
local store = require("rfc-browser.core.store")
local viewer = require("rfc-browser.ui.viewer")
local home = require("rfc-browser.ui.home")
local tabs = require("rfc-browser.ui.tabs")

local M = {}

-- 設定を適用する
function M.setup(opts)
    return config.setup(opts)
end

-- ドキュメントのタイトルを取り出す
local function doc_title(doc)
    local meta = doc.meta or {}
    if meta.title and meta.title ~= "" then
        return meta.title
    end
    if doc.ast and doc.ast.front and doc.ast.front.title then
        return doc.ast.front.title
    end
    return ""
end

-- トップページを開く
function M.home()
    return tabs.home_tab()
end

-- RFCを開く
-- input: 9110 / "RFC9110" など
-- opts: { format = "xml" | "html" | "txt", width = number, on_before_open = function(doc) }
function M.open(input, opts)
    local number = util.normalize_number(input)
    if not number then
        util.notify("Please specify an RFC number (e.g. :RFCBrowser 9110)", vim.log.levels.ERROR)
        return
    end

    opts = opts or {}
    rfc.load(number, opts, function(err, doc)
        if err then
            util.notify(err, vim.log.levels.ERROR)
            return
        end

        -- 閲覧履歴を記録する
        store.add_recent(number, doc_title(doc))

        if opts.on_before_open then
            pcall(opts.on_before_open, doc)
        end

        tabs.open_doc(doc, opts)
    end)
end

-- 現在のRFCバッファを再レンダリングする
function M.refresh()
    local entry = tabs.active_entry()
    if entry then
        if entry.kind == "rfc" then
            viewer.refresh(entry.state.body_buf)
        else
            home.refresh(entry.state.buf)
        end
        return
    end

    local buf = vim.api.nvim_get_current_buf()
    viewer.refresh(buf)
end

return M
