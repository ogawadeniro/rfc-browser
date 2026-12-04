-- RFCBrowserのタブバーを管理するモジュール
local util = require("rfc-browser.util")

local M = {}

-- タブバー用のハイライト
local function define_highlights()
    vim.api.nvim_set_hl(0, "RfcBrowserTabbar", { link = "Pmenu", default = true })
    vim.api.nvim_set_hl(0, "RfcBrowserTabActive", { link = "PmenuSel", default = true })
    vim.api.nvim_set_hl(0, "RfcBrowserTabSeparator", { link = "Comment", default = true })
end

define_highlights()

-- タブバーを開く
function M.open(opts)
    opts = opts or {}
    local width = math.max(opts.width or vim.o.columns, 1)

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false

    local win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = opts.row or 0,
        col = opts.col or 0,
        width = width,
        height = 1,
        style = "minimal",
        focusable = false,
        zindex = opts.zindex or 75,
    })

    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = false
    vim.wo[win].winhighlight = "Normal:RfcBrowserTabbar,EndOfBuffer:RfcBrowserTabbar"

    local bar = { buf = buf, win = win, width = width }
    M.render(bar, {}, width)
    return bar
end

-- タブ一覧を描画する
-- items: { { label = string, active = boolean }, ... }
function M.render(bar, items, width)
    if not bar or not bar.buf or not vim.api.nvim_buf_is_valid(bar.buf) then
        return
    end

    width = math.max(width or bar.width or vim.o.columns, 1)
    local line = " "
    local marks = {}

    for index, item in ipairs(items or {}) do
        if index > 1 then
            local sep_start = #line
            line = line .. "│"
            marks[#marks + 1] = {
                col = sep_start,
                end_col = #line,
                hl = "RfcBrowserTabSeparator",
            }
        end
        local start_col = #line
        line = line .. " " .. item.label
        if item.active then
            marks[#marks + 1] = {
                col = start_col,
                end_col = #line,
                hl = "RfcBrowserTabActive",
            }
        end
    end

    line = line .. " "

    -- 幅に収まらない場合は末尾を省略する
    if util.display_width(line) > width then
        local truncated = util.truncate(line, width)
        local limit = #truncated
        local clipped = {}
        for _, mark in ipairs(marks) do
            if mark.col < limit then
                mark.end_col = math.min(mark.end_col, limit)
                clipped[#clipped + 1] = mark
            end
        end
        line = truncated
        marks = clipped
    end

    vim.bo[bar.buf].modifiable = true
    vim.api.nvim_buf_set_lines(bar.buf, 0, -1, false, { line })
    vim.bo[bar.buf].modifiable = false

    local ns = vim.api.nvim_create_namespace("rfc-browser-tabbar")
    vim.api.nvim_buf_clear_namespace(bar.buf, ns, 0, -1)
    for _, mark in ipairs(marks) do
        pcall(vim.api.nvim_buf_set_extmark, bar.buf, ns, 0, mark.col, {
            end_col = mark.end_col,
            hl_group = mark.hl,
            priority = 20,
        })
    end
end

-- タブバーの位置と幅を更新する
function M.resize(bar, opts)
    opts = opts or {}
    if not bar or not bar.win or not vim.api.nvim_win_is_valid(bar.win) then
        return
    end
    local width = math.max(opts.width or bar.width or vim.o.columns, 1)
    bar.width = width
    pcall(vim.api.nvim_win_set_config, bar.win, {
        relative = "editor",
        row = opts.row or 0,
        col = opts.col or 0,
        width = width,
        height = 1,
    })
end

-- タブバーを閉じる
function M.close(bar)
    if not bar then
        return
    end
    if bar.win and vim.api.nvim_win_is_valid(bar.win) then
        pcall(vim.api.nvim_win_close, bar.win, true)
    end
    if bar.buf and vim.api.nvim_buf_is_valid(bar.buf) then
        pcall(vim.api.nvim_buf_delete, bar.buf, { force = true })
    end
end

return M
