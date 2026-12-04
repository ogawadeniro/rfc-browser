-- RFCの表示バッファとウィンドウを管理するモジュール
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local rfc = require("rfc-browser.core.rfc")

local M = {}

-- extmark用の名前空間
M.namespace = vim.api.nvim_create_namespace("rfc-browser")

-- バッファごとの表示状態
local states = setmetatable({}, { __mode = "k" })
M.states = states

-- ハイライトグループを定義する
local function define_highlights()
    local groups = {
        RfcBrowserHeading1 = "@markup.heading.1",
        RfcBrowserHeading2 = "@markup.heading.2",
        RfcBrowserHeading3 = "@markup.heading.3",
        RfcBrowserMeta = "Comment",
        RfcBrowserLink = "@markup.link",
        RfcBrowserEmph = "@markup.italic",
        RfcBrowserStrong = "@markup.bold",
        RfcBrowserCode = "@markup.raw",
        RfcBrowserUnderline = "@markup.underline",
    }
    for name, link in pairs(groups) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end
end

define_highlights()

-- extmarkをバッファへ適用する
local function apply_marks(buf, result)
    local ns = M.namespace
    for _, mark in ipairs(result.marks) do
        local text = result.lines[mark.line]
        if text then
            local col = math.min(mark.col, #text)
            local end_col = math.min(mark.end_col or #text, #text)
            local opts = {
                end_col = end_col,
                priority = 100,
            }
            if mark.hl then
                opts.hl_group = mark.hl
            end
            pcall(vim.api.nvim_buf_set_extmark, buf, ns, mark.line - 1, col, opts)
        end
    end
end

-- バッファへレンダリング結果を書き込む
local function render_into(buf, doc, width)
    local result = rfc.render(doc, {
        width = width,
        show_boilerplate = config.options.show_boilerplate,
    })

    local ns = M.namespace
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, result.lines)
    vim.bo[buf].modifiable = false

    apply_marks(buf, result)
    return result
end

-- ウィンドウに合わせた本文幅を計算する
local function calc_width(win)
    if config.options.text_width then
        return config.options.text_width
    end
    return math.max(vim.api.nvim_win_get_width(win) - 4, 20)
end

-- バッファローカルのキーマップを設定する
local function set_keymaps(buf)
    local actions = require("rfc-browser.ui.actions")
    local km = config.options.keymaps

    vim.keymap.set("n", km.close, function()
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end, { buffer = buf, nowait = true, desc = "RFC: 閉じる" })

    vim.keymap.set("n", km.follow, function()
        actions.follow(buf)
    end, { buffer = buf, nowait = true, desc = "RFC: リンクへジャンプ" })

    vim.keymap.set("n", km.next_section, function()
        actions.goto_section_offset(buf, 1)
    end, { buffer = buf, nowait = true, desc = "RFC: 次のセクション" })

    vim.keymap.set("n", km.prev_section, function()
        actions.goto_section_offset(buf, -1)
    end, { buffer = buf, nowait = true, desc = "RFC: 前のセクション" })

    vim.keymap.set("n", km.toc, function()
        actions.open_toc(buf)
    end, { buffer = buf, nowait = true, desc = "RFC: 目次" })
end

-- バッファの表示オプションを整える
local function set_buffer_options(buf)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "rfc"
    vim.wo.wrap = false
    vim.wo.number = false
    vim.wo.relativenumber = false
    vim.wo.signcolumn = "no"
    vim.wo.list = false
    vim.wo.cursorline = true
end

-- ドキュメントを表示する
function M.show(doc, opts)
    opts = opts or {}

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, buf)
    set_buffer_options(buf)

    local win = vim.api.nvim_get_current_win()
    local width = opts.width or calc_width(win)
    local result = render_into(buf, doc, width)

    states[buf] = {
        doc = doc,
        width = width,
        result = result,
    }

    set_keymaps(buf)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    return buf
end

-- 現在のウィンドウ幅に合わせて再レンダリングする
function M.refresh(buf)
    local state = states[buf]
    if not state then
        return
    end
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        return
    end
    local width = calc_width(win)
    local cursor = vim.api.nvim_win_get_cursor(win)
    state.width = width
    state.result = render_into(buf, state.doc, width)
    pcall(vim.api.nvim_win_set_cursor, win, {
        math.min(cursor[1], #state.result.lines),
        cursor[2],
    })
end

-- リサイズ時に自動で再レンダリングする
local resize_group = vim.api.nvim_create_augroup("RfcBrowserResize", { clear = false })
vim.api.nvim_create_autocmd("WinResized", {
    group = resize_group,
    callback = function()
        vim.schedule(function()
            for buf in pairs(states) do
                if vim.api.nvim_buf_is_loaded(buf) then
                    M.refresh(buf)
                end
            end
        end)
    end,
})

return M
