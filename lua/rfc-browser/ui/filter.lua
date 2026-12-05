-- RFC検索のフィルターウィンドウ
local config = require("rfc-browser.config")
local footer_ui = require("rfc-browser.ui.footer")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- ハイライト
local function define_highlights()
    vim.api.nvim_set_hl(0, "RfcBrowserFilterHeader", { link = "Title", default = true })
    vim.api.nvim_set_hl(0, "RfcBrowserFilterClear", { link = "DiagnosticWarn", default = true })
end

define_highlights()

-- 現在のフィルターを複製する
local function clone_filters(filters)
    local out = {
        statuses = {},
        streams = {},
        hide_obsoleted = filters and filters.hide_obsoleted == true or false,
    }
    for _, value in ipairs(filters and filters.statuses or {}) do
        out.statuses[value] = true
    end
    for _, value in ipairs(filters and filters.streams or {}) do
        out.streams[value] = true
    end
    return out
end

-- フィルターを配列形式へ戻す
local function export_filters(selected)
    local out = {
        statuses = {},
        streams = {},
        hide_obsoleted = selected.hide_obsoleted,
    }
    for value, enabled in pairs(selected.statuses) do
        if enabled then
            out.statuses[#out.statuses + 1] = value
        end
    end
    for value, enabled in pairs(selected.streams) do
        if enabled then
            out.streams[#out.streams + 1] = value
        end
    end
    table.sort(out.statuses)
    table.sort(out.streams)
    return out
end

-- 表示内容を組み立てる
local function build_view(items, selected)
    local lines = {}
    local marks = {}
    local line_items = {}
    local selectable_lines = {}

    local function push(text, hl)
        lines[#lines + 1] = text
        if hl then
            marks[#marks + 1] = {
                line = #lines,
                col = 0,
                end_col = #text,
                hl = hl,
            }
        end
    end

    for _, item in ipairs(items) do
        if item.kind == "toggle" then
            local checked = selected[item.key] and "x" or " "
            push(("   [%s] %s"):format(checked, item.label))
            line_items[#lines] = item
            selectable_lines[#selectable_lines + 1] = #lines
        elseif item.kind == "header" then
            if #lines > 0 then
                push("")
            end
            push(" " .. item.label, "RfcBrowserFilterHeader")
        elseif item.kind == "option" then
            local checked = selected[item.category][item.value] and "x" or " "
            push(("   [%s] %s"):format(checked, item.value))
            line_items[#lines] = item
            selectable_lines[#selectable_lines + 1] = #lines
        end
    end

    push("")
    push(" [ Clear filters ]", "RfcBrowserFilterClear")
    line_items[#lines] = { kind = "clear" }
    selectable_lines[#selectable_lines + 1] = #lines

    return lines, marks, line_items, selectable_lines
end

-- フィルターウィンドウを開く
-- filters: { statuses = {}, streams = {}, hide_obsoleted = boolean }
-- cb(filters or nil)
function M.open(filters, statuses, streams, cb)
    local selected = clone_filters(filters)

    local items = {
        { kind = "header", label = "Obsoleted" },
        { kind = "toggle", key = "hide_obsoleted", label = "Hide obsoleted" },
        { kind = "header", label = "Status" },
    }
    for _, status in ipairs(statuses or {}) do
        items[#items + 1] = {
            kind = "option",
            category = "statuses",
            value = status,
        }
    end
    items[#items + 1] = { kind = "header", label = "Stream" }
    for _, stream in ipairs(streams or {}) do
        items[#items + 1] = {
            kind = "option",
            category = "streams",
            value = stream,
        }
    end

    local lines, marks, line_items, selectable_lines = build_view(items, selected)
    local cols = vim.o.columns
    local rows = vim.o.lines - vim.o.cmdheight
    local width = 44
    local max_height = math.max(math.min(rows - 4, 16), 1)
    local height = math.min(#lines, max_height)
    local row = math.max(math.floor((rows - (height + 4)) / 2), 0)
    local col = math.max(math.floor((cols - width) / 2), 0)

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false

    local parent_win = vim.api.nvim_get_current_win()
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        row = row,
        col = col,
        width = width,
        height = height,
        style = "minimal",
        border = "rounded",
        title = " RFC filters ",
        title_pos = "center",
        zindex = z.MODAL,
    })

    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = true
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"

    -- ヘルプはスクロールしない固定バーとして最下部に表示する
    local help = footer_ui.open({
        row = row + height + 2,
        col = col,
        width = width,
        height = 2,
        rows = {
            {
                { key = "<Space>", desc = "toggle" },
                { key = "<CR>", desc = "apply" },
            },
            {
                { key = "<Esc>/q", desc = "cancel" },
            },
        },
        zindex = z.MODAL_HELP,
    })

    local namespace = vim.api.nvim_create_namespace("rfc-browser-filter")

    local function draw()
        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].modifiable = false
        vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
        for _, mark in ipairs(marks) do
            pcall(vim.api.nvim_buf_set_extmark, buf, namespace, mark.line - 1, mark.col, {
                end_col = mark.end_col,
                hl_group = mark.hl,
                priority = 20,
            })
        end
    end

    local function close(result)
        if win and vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, true)
        end
        if buf and vim.api.nvim_buf_is_valid(buf) then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
        footer_ui.close(help)
        if parent_win and vim.api.nvim_win_is_valid(parent_win) then
            pcall(vim.api.nvim_set_current_win, parent_win)
        end
        cb(result)
    end

    local function current_item()
        return line_items[vim.api.nvim_win_get_cursor(win)[1]]
    end

    local function rebuild()
        lines, marks, line_items, selectable_lines = build_view(items, selected)
        draw()
        local current_line = vim.api.nvim_win_get_cursor(win)[1]
        if not line_items[current_line] then
            current_line = selectable_lines[1] or 1
        end
        pcall(vim.api.nvim_win_set_cursor, win, { current_line, 0 })
    end

    local function move(delta)
        local current_line = vim.api.nvim_win_get_cursor(win)[1]
        local index = 1
        for i, line in ipairs(selectable_lines) do
            if line == current_line then
                index = i
                break
            end
        end
        index = math.max(1, math.min(#selectable_lines, index + delta))
        pcall(vim.api.nvim_win_set_cursor, win, { selectable_lines[index], 0 })
    end

    local function clear()
        selected.statuses = {}
        selected.streams = {}
        selected.hide_obsoleted = false
        rebuild()
        pcall(vim.api.nvim_win_set_cursor, win, { selectable_lines[1] or 1, 0 })
    end

    local function toggle()
        local item = current_item()
        if not item then
            return
        end
        if item.kind == "toggle" then
            selected[item.key] = not selected[item.key]
            rebuild()
        elseif item.kind == "option" then
            if selected[item.category][item.value] then
                selected[item.category][item.value] = nil
            else
                selected[item.category][item.value] = true
            end
            rebuild()
        elseif item.kind == "clear" then
            clear()
        end
    end

    local function decide()
        local item = current_item()
        if item and item.kind == "clear" then
            clear()
            return
        end
        close(export_filters(selected))
    end

    draw()
    pcall(vim.api.nvim_win_set_cursor, win, { selectable_lines[1] or 1, 0 })

    vim.keymap.set("n", "j", function()
        move(1)
    end, { buffer = buf, nowait = true, desc = "RFC: Next item" })
    vim.keymap.set("n", "<Down>", function()
        move(1)
    end, { buffer = buf, nowait = true, desc = "RFC: Next item" })
    vim.keymap.set("n", "k", function()
        move(-1)
    end, { buffer = buf, nowait = true, desc = "RFC: Previous item" })
    vim.keymap.set("n", "<Up>", function()
        move(-1)
    end, { buffer = buf, nowait = true, desc = "RFC: Previous item" })
    vim.keymap.set("n", "gg", function()
        pcall(vim.api.nvim_win_set_cursor, win, { selectable_lines[1] or 1, 0 })
    end, { buffer = buf, nowait = true, desc = "RFC: First item" })
    vim.keymap.set("n", "G", function()
        pcall(vim.api.nvim_win_set_cursor, win, { selectable_lines[#selectable_lines] or 1, 0 })
    end, { buffer = buf, nowait = true, desc = "RFC: Last item" })
    vim.keymap.set("n", "<Space>", toggle, { buffer = buf, nowait = true, desc = "RFC: Toggle filter" })
    vim.keymap.set("n", config.key("help"), function()
        require("rfc-browser.ui.help").toggle(buf)
    end, { buffer = buf, nowait = true, desc = config.descs().help })
    vim.keymap.set("n", "<CR>", decide, { buffer = buf, nowait = true, desc = "RFC: Apply" })
    vim.keymap.set("n", "<Esc>", function()
        close(nil)
    end, { buffer = buf, nowait = true, desc = "RFC: Cancel" })
    vim.keymap.set("n", "q", function()
        close(nil)
    end, { buffer = buf, nowait = true, desc = "RFC: Cancel" })
end

return M
