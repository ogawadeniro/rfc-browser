-- RFCBrowserウィンドウの下部にキーバインドのヘルプを表示するフッター
local util = require("rfc-browser.util")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- フッターの背景色をテーマに合わせて変える
local function define_highlight()
    -- Pmenu をベースにすることで、背景色が付いた読みやすい帯になる
    vim.api.nvim_set_hl(0, "RfcBrowserHelp", { link = "Pmenu", default = true })
end

define_highlight()

-- 画面下部のフッター行（0始まり）を返す
function M.row()
    local usable_lines = math.max(vim.o.lines - vim.o.cmdheight, 1)
    return math.max(usable_lines - 2, 0)
end

-- フッターを開く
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
        row = opts.row or M.row(),
        col = opts.col or 0,
        width = width,
        height = 1,
        style = "minimal",
        -- フッターへフォーカスが移らないようにする
        focusable = false,
        zindex = opts.zindex or z.CHROME,
    })

    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = false
    vim.wo[win].winhighlight = "Normal:RfcBrowserHelp,EndOfBuffer:RfcBrowserHelp"

    local footer = { buf = buf, win = win, width = width }
    M.set(footer, opts.text or "")
    return footer
end

-- フッターの文言を差し替える
function M.set(footer, text)
    if not footer or not footer.buf or not vim.api.nvim_buf_is_valid(footer.buf) then
        return
    end
    local width = math.max((footer.width or vim.o.columns) - 1, 1)
    local line = util.truncate(" " .. tostring(text or ""), width)
    vim.bo[footer.buf].modifiable = true
    vim.api.nvim_buf_set_lines(footer.buf, 0, -1, false, { line })
    vim.bo[footer.buf].modifiable = false
end

-- 画面サイズに合わせてフッターの位置と幅を更新する
function M.resize(footer, opts)
    opts = opts or {}
    if not footer or not footer.win or not vim.api.nvim_win_is_valid(footer.win) then
        return
    end
    local width = math.max(opts.width or footer.width or vim.o.columns, 1)
    footer.width = width
    pcall(vim.api.nvim_win_set_config, footer.win, {
        relative = "editor",
        row = opts.row or M.row(),
        col = opts.col or 0,
        width = width,
        height = 1,
    })
    M.set(footer, opts.text or "")
end

-- フッターを閉じる
function M.close(footer)
    if not footer then
        return
    end
    if footer.win and vim.api.nvim_win_is_valid(footer.win) then
        pcall(vim.api.nvim_win_close, footer.win, true)
    end
    if footer.buf and vim.api.nvim_buf_is_valid(footer.buf) then
        pcall(vim.api.nvim_buf_delete, footer.buf, { force = true })
    end
end

return M
