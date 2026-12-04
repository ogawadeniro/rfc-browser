-- RFCBrowser全体を囲う外枠を管理するモジュール
local config = require("rfc-browser.config")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- エディターに対する表示割合から外枠と内側領域を計算する
function M.layout()
    local cols = math.max(vim.o.columns, 20)
    local rows = math.max(vim.o.lines - vim.o.cmdheight, 6)
    local percent = tonumber(config.options.window_percent) or 100
    percent = math.max(1, math.min(100, percent))

    local outer_width = math.max(math.floor(cols * percent / 100), 4)
    local outer_height = math.max(math.floor(rows * percent / 100), 4)
    outer_width = math.min(outer_width, cols)
    outer_height = math.min(outer_height, rows)

    local row = math.max(math.floor((rows - outer_height) / 2), 0)
    local col = math.max(math.floor((cols - outer_width) / 2), 0)
    local width = math.max(outer_width - 2, 1)
    local height = math.max(outer_height - 2, 1)

    return {
        row = row,
        col = col,
        width = width,
        height = height,
        inner = {
            top = row + 1,
            bottom = row + height,
            left = col + 1,
            right = col + width,
            width = width,
            height = height,
        },
    }
end

-- 外枠を開く
function M.open()
    local layout = M.layout()

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false

    local win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = layout.row,
        col = layout.col,
        width = layout.width,
        height = layout.height,
        style = "minimal",
        border = "rounded",
        title = " RFC Browser ",
        title_pos = "center",
        focusable = false,
        zindex = z.FRAME,
    })

    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"
    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = false

    return {
        buf = buf,
        win = win,
        layout = layout,
    }
end

-- 外枠の位置とサイズを更新する
function M.resize(frame, layout)
    if not frame or not frame.win or not vim.api.nvim_win_is_valid(frame.win) then
        return
    end
    layout = layout or M.layout()
    frame.layout = layout
    pcall(vim.api.nvim_win_set_config, frame.win, {
        relative = "editor",
        row = layout.row,
        col = layout.col,
        width = layout.width,
        height = layout.height,
        title = " RFC Browser ",
        title_pos = "center",
    })
end

-- 外枠を閉じる
function M.close(frame)
    if not frame then
        return
    end
    if frame.win and vim.api.nvim_win_is_valid(frame.win) then
        pcall(vim.api.nvim_win_close, frame.win, true)
    end
    if frame.buf and vim.api.nvim_buf_is_valid(frame.buf) then
        pcall(vim.api.nvim_buf_delete, frame.buf, { force = true })
    end
end

return M
