-- 表示バッファ内のジャンプや目次を扱うモジュール
local util = require("rfc-browser.util")

local M = {}

-- 表示状態を取り出す
local function get_state(buf)
    local viewer = require("rfc-browser.ui.viewer")
    return viewer.states[buf], viewer.namespace
end

-- 指定行へカーソルを移動する
local function jump_to_line(buf, line)
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    pcall(vim.api.nvim_win_set_cursor, win, { math.max(line, 1), 0 })
end

-- リンク先へジャンプする
function M.jump(buf, target)
    local state = get_state(buf)
    if not state then
        return
    end

    -- セクション
    local section = state.result.section_by_anchor[target]
    if section then
        jump_to_line(buf, section.line)
        return
    end

    -- 参考文献エントリ
    local reference = state.result.reference_lines and state.result.reference_lines[target]
    if reference then
        jump_to_line(buf, reference)
        return
    end

    -- 外部リンク
    if target:match("^https?://") or target:match("^mailto:") then
        vim.ui.open(target)
        return
    end

    util.notify("リンク先が見つかりません: " .. tostring(target), vim.log.levels.WARN)
end

-- カーソル位置のリンクを開く
function M.follow(buf)
    local state = get_state(buf)
    if not state then
        return
    end

    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    local cursor = vim.api.nvim_win_get_cursor(win)
    local row = cursor[1] - 1
    local col = cursor[2]

    local chosen = nil
    for _, link in ipairs(state.result.links or {}) do
        if link.line - 1 == row then
            local start_col = link.col
            local end_col = link.end_col or start_col
            if col >= start_col and col <= end_col then
                chosen = link.user_data
                break
            end
            chosen = chosen or link.user_data
        end
    end

    if not chosen then
        util.notify("カーソル位置にリンクがありません", vim.log.levels.WARN)
        return
    end

    if chosen.external then
        vim.ui.open(chosen.target)
    else
        M.jump(buf, chosen.target)
    end
end

-- 前後のセクションへ移動する
function M.goto_section_offset(buf, direction)
    local state = get_state(buf)
    if not state then
        return
    end

    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    local line = vim.api.nvim_win_get_cursor(win)[1]
    local sections = state.result.sections

    local target = nil
    if direction > 0 then
        for _, section in ipairs(sections) do
            if section.line > line then
                target = section
                break
            end
        end
    else
        for i = #sections, 1, -1 do
            if sections[i].line < line then
                target = sections[i]
                break
            end
        end
    end

    if not target then
        util.notify(direction > 0 and "次のセクションがありません" or "前のセクションがありません", vim.log.levels.INFO)
        return
    end
    jump_to_line(buf, target.line)
end

-- セクション番号を表示用に整形する
local function format_number(number)
    if not number then
        return nil
    end
    local appendix = number:match("^appendix%.(.+)$")
    if appendix then
        return appendix:upper()
    end
    return number
end

-- 目次をフローティングウィンドウで開く
function M.open_toc(buf)
    local state = get_state(buf)
    if not state or #state.result.sections == 0 then
        util.notify("目次がありません", vim.log.levels.INFO)
        return
    end

    local sections = state.result.sections
    local lines = {}
    for _, section in ipairs(sections) do
        local indent = string.rep("  ", math.max(section.depth - 1, 0))
        local number = format_number(section.number)
        lines[#lines + 1] = indent .. (number and (number .. "  ") or "") .. section.title
    end

    local fbuf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(fbuf, 0, -1, false, lines)
    vim.bo[fbuf].modifiable = false
    vim.bo[fbuf].bufhidden = "wipe"
    vim.bo[fbuf].filetype = "rfc-toc"

    local width = math.min(90, math.max(30, vim.o.columns - 10))
    local height = math.min(#lines, math.max(5, vim.o.lines - 10))
    local row = math.floor((vim.o.lines - height) / 2)
    local col = math.floor((vim.o.columns - width) / 2)

    local fwin = vim.api.nvim_open_win(fbuf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = row,
        col = col,
        style = "minimal",
        border = "rounded",
        title = " Table of Contents ",
    })
    vim.wo[fwin].wrap = false
    vim.wo[fwin].cursorline = true

    local function close()
        if vim.api.nvim_win_is_valid(fwin) then
            vim.api.nvim_win_close(fwin, true)
        end
    end

    vim.keymap.set("n", "<CR>", function()
        local index = vim.api.nvim_win_get_cursor(fwin)[1]
        local section = sections[index]
        close()
        if section then
            jump_to_line(buf, section.line)
        end
    end, { buffer = fbuf, nowait = true, desc = "RFC: セクションへジャンプ" })

    vim.keymap.set("n", "q", close, { buffer = fbuf, nowait = true, desc = "RFC: 閉じる" })
    vim.keymap.set("n", "<Esc>", close, { buffer = fbuf, nowait = true, desc = "RFC: 閉じる" })
end

return M
