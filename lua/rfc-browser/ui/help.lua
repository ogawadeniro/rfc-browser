-- 現在のバッファのキーマップをフローティングウィンドウで表示する
local z = require("rfc-browser.ui.zindex")

local M = {}

-- 開いているヘルプの状態
local state = nil

-- バッファのキーマップを表示用の行にまとめる
local function format_maps(buf)
    local config = require("rfc-browser.config")

    -- 設定側のキー表記に合わせる（<C-I> を <C-i> にするなど）
    local function configured_lhs(lhs)
        -- 完全一致を優先する（大文字小文字だけが違うキーを取り違えないように）
        for _, value in pairs(config.options.keymaps) do
            if type(value) == "table" and value.key == lhs then
                return value.key
            end
        end
        -- 制御キーの大文字小文字を設定側に揃える
        for _, value in pairs(config.options.keymaps) do
            if type(value) == "table" and value.key and value.key:lower() == lhs:lower() then
                return value.key
            end
        end
        return lhs
    end

    local rows = {}
    for _, mode in ipairs({ "n", "i" }) do
        for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, mode)) do
            -- ヘルプ自身を開くキーは一覧から除く
            if map.lhs ~= "g?" then
                local desc = (map.desc or ""):gsub("^RFC: ", "")
                rows[#rows + 1] = { mode = mode, lhs = configured_lhs(map.lhs), desc = desc }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.mode ~= b.mode then
            return a.mode < b.mode
        end
        return a.lhs < b.lhs
    end)
    return rows
end

-- ヘルプを閉じる
local function close()
    local saved = state
    state = nil
    if saved and saved.win and vim.api.nvim_win_is_valid(saved.win) then
        pcall(vim.api.nvim_win_close, saved.win, true)
    end
    -- 開く前にフォーカスしていたウィンドウへ戻す
    if saved and saved.parent_win and vim.api.nvim_win_is_valid(saved.parent_win) then
        pcall(vim.api.nvim_set_current_win, saved.parent_win)
    end
end

-- ヘルプを閉じる（外部から呼べるようにする）
function M.close()
    close()
end

-- キーマップヘルプを開く。開いていれば閉じる
function M.toggle(buf)
    if state then
        close()
        return
    end
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return
    end

    local rows = format_maps(buf)
    if #rows == 0 then
        return
    end

    local lines = {}
    local width = 20
    for _, row in ipairs(rows) do
        local mode = row.mode == "i" and "[i] " or ""
        local line = string.format("%-12s %s%s", row.lhs, mode, row.desc)
        lines[#lines + 1] = line
        width = math.max(width, vim.fn.strdisplaywidth(line))
    end
    width = math.min(width + 2, vim.o.columns - 4)
    local height = math.min(#lines, math.max(vim.o.lines - 4, 1))

    local help_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[help_buf].buftype = "nofile"
    vim.bo[help_buf].bufhidden = "wipe"
    vim.bo[help_buf].swapfile = false
    vim.api.nvim_buf_set_lines(help_buf, 0, -1, false, lines)
    vim.bo[help_buf].modifiable = false

    local row = math.max(math.floor((vim.o.lines - height) / 2) - 1, 0)
    local col = math.max(math.floor((vim.o.columns - width) / 2), 0)
    local parent_win = vim.api.nvim_get_current_win()
    local win = vim.api.nvim_open_win(help_buf, true, {
        relative = "editor",
        row = row,
        col = col,
        width = width,
        height = height,
        style = "minimal",
        border = "rounded",
        title = " Keymaps ",
        title_pos = "center",
        zindex = z.MODAL,
    })
    vim.wo[win].wrap = false
    vim.wo[win].cursorline = false

    vim.keymap.set("n", "q", close, { buffer = help_buf, nowait = true, desc = "Close help" })
    vim.keymap.set("n", "<Esc>", close, { buffer = help_buf, nowait = true, desc = "Close help" })
    vim.keymap.set("n", "g?", close, { buffer = help_buf, nowait = true, desc = "Close help" })

    state = { win = win, buf = help_buf, parent_win = parent_win }
end

return M
