-- プラグインの公開API
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local rfc = require("rfc-browser.core.rfc")
local viewer = require("rfc-browser.ui.viewer")

local M = {}

-- 設定を適用する
function M.setup(opts)
    return config.setup(opts)
end

-- RFCを開く
-- input: 9110 / "RFC9110" など
-- opts: { format = "xml" | "txt", width = number }
function M.open(input, opts)
    local number = util.normalize_number(input)
    if not number then
        util.notify("RFC番号を指定してください（例: :RFCBrowser 9110）", vim.log.levels.ERROR)
        return
    end

    opts = opts or {}
    rfc.load(number, opts, function(err, doc)
        if err then
            util.notify(err, vim.log.levels.ERROR)
            return
        end
        viewer.show(doc, opts)
    end)
end

-- 現在のRFCバッファを再レンダリングする
function M.refresh()
    local buf = vim.api.nvim_get_current_buf()
    viewer.refresh(buf)
end

return M
