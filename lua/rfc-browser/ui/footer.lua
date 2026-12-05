-- RFCBrowserウィンドウの下部にキーバインドのヘルプを表示するフッター
local util = require("rfc-browser.util")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- フッターのextmark用名前空間
local namespace = vim.api.nvim_create_namespace("rfc-browser-footer")
M.namespace = namespace

-- フッターの背景色をテーマに合わせて変える
local function define_highlight()
    -- Pmenu をベースにすることで、背景色が付いた読みやすい帯になる
    vim.api.nvim_set_hl(0, "RfcBrowserHelp", { link = "Pmenu", default = true })
    -- タブの色を定義してから、チップの色に使う
    require("rfc-browser.ui.tabbar")
    local active = vim.api.nvim_get_hl(0, { name = "RfcBrowserTabActive" })
    local inactive = vim.api.nvim_get_hl(0, { name = "RfcBrowserTabInactive" })
    -- キー側はアクティブタブ、説明側は非アクティブタブの色にする
    vim.api.nvim_set_hl(0, "RfcBrowserFooterKey", { fg = active.fg, bg = active.bg, default = true })
    vim.api.nvim_set_hl(0, "RfcBrowserFooterDesc", { fg = inactive.fg, bg = inactive.bg, default = true })
    -- 角は背景なしで、それぞれの側の背景色を文字色にする
    vim.api.nvim_set_hl(0, "RfcBrowserFooterChipKey", { fg = active.bg, default = true })
    vim.api.nvim_set_hl(0, "RfcBrowserFooterChipDesc", { fg = inactive.bg, default = true })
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
        height = opts.height or 1,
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

    local footer = { buf = buf, win = win, width = width, height = opts.height or 1 }
    if opts.rows then
        M.set_rows(footer, opts.rows)
    elseif opts.items then
        M.set_items(footer, opts.items)
    else
        M.set(footer, opts.text or "")
    end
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
    vim.api.nvim_buf_clear_namespace(footer.buf, namespace, 0, -1)
end

-- キー名の配列から、フッター表示用の項目を作る
function M.items(names, context)
    local config = require("rfc-browser.config")
    -- ペアの相手側は代表側にまとめる
    local paired = {}
    for _, name in ipairs(names) do
        local pair = config.keymap_pair(name)
        if pair then
            paired[pair] = true
        end
    end

    local items = {}
    for _, name in ipairs(names) do
        if not paired[name] then
            local key = config.key(name)
            local pair = config.keymap_pair(name)
            if pair then
                key = key .. "/" .. config.key(pair)
            end
            local help = config.keymap_help(name, context)
            if key and key ~= "" and help and help ~= "" then
                items[#items + 1] = { key = key, desc = help }
            end
        end
    end
    return items
end

-- キーと説明を「キー:説明」の形にしてフッターに表示する
function M.set_items(footer, items)
    M.set_rows(footer, { items })
end

-- 行ごとの項目をフッターに表示する
function M.set_rows(footer, rows)
    if not footer or not footer.buf or not vim.api.nvim_buf_is_valid(footer.buf) then
        return
    end
    local width = math.max((footer.width or vim.o.columns) - 1, 1)
    local lines = {}
    local spans = {}
    for row_index, items in ipairs(rows or {}) do
        local parts = {}
        local col = 0
        for index, item in ipairs(items or {}) do
            if index > 1 then
                parts[#parts + 1] = " "
                col = col + 1
            end
            local left = "" .. tostring(item.key or "") .. " "
            local right = " " .. tostring(item.desc or "") .. ""
            local text = left .. right
            parts[#parts + 1] = text
            local start_col = col
            spans[#spans + 1] = {
                row = row_index - 1,
                start_col = start_col,
                end_col = start_col + 3,
                hl = "RfcBrowserFooterChipKey",
            }
            spans[#spans + 1] = {
                row = row_index - 1,
                start_col = start_col + 3,
                end_col = start_col + #left,
                hl = "RfcBrowserFooterKey",
            }
            spans[#spans + 1] = {
                row = row_index - 1,
                start_col = start_col + #left,
                end_col = start_col + #text - 3,
                hl = "RfcBrowserFooterDesc",
            }
            spans[#spans + 1] = {
                row = row_index - 1,
                start_col = start_col + #text - 3,
                end_col = start_col + #text,
                hl = "RfcBrowserFooterChipDesc",
            }
            col = col + #text
        end
        lines[#lines + 1] = util.truncate(" " .. table.concat(parts), width)
    end

    vim.bo[footer.buf].modifiable = true
    vim.api.nvim_buf_set_lines(footer.buf, 0, -1, false, lines)
    vim.bo[footer.buf].modifiable = false

    -- 項目ごとに非アクティブタブと同じ色を付ける
    -- 項目間のスペースは着色しない
    vim.api.nvim_buf_clear_namespace(footer.buf, namespace, 0, -1)
    for _, span in ipairs(spans) do
        local line = lines[span.row + 1] or ""
        local start_col = span.start_col + 1
        local end_col = math.min(span.end_col + 1, #line)
        if start_col < end_col then
            pcall(vim.api.nvim_buf_set_extmark, footer.buf, namespace, span.row, start_col, {
                end_col = end_col,
                hl_group = span.hl,
            })
        end
    end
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
        height = footer.height or 1,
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
