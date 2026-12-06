-- RFCのメタデータと関連RFCを表示するモジュール
local config = require("rfc-browser.config")
local footer_ui = require("rfc-browser.ui.footer")
local util = require("rfc-browser.util")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- 表示中のメタデータパネル
local current = nil

-- ハイライト
local function define_highlights()
    local groups = {
        RfcBrowserMetaLabel = "Comment",
        RfcBrowserMetaTitle = "Title",
        RfcBrowserMetaHint = "Comment",
        RfcBrowserMetaLink = "RfcBrowserLink",
    }
    for name, link in pairs(groups) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end
end

define_highlights()

-- ラベルの表示幅
local LABEL_WIDTH = 14

-- タイトルを取り出す
local function title_of(doc)
    local meta = doc.meta or {}
    if meta.title and meta.title ~= "" then
        return meta.title
    end
    if doc.ast and doc.ast.front then
        return doc.ast.front.title or ""
    end
    return ""
end

-- フォーマット一覧を組み立てる
local function formats_of(doc, entry)
    local formats = {}
    for name in pairs(entry.formats or {}) do
        formats[#formats + 1] = name
    end
    table.sort(formats)
    if #formats == 0 and doc.format then
        formats[1] = tostring(doc.format):upper()
    end
    return table.concat(formats, ", ")
end

-- 表示内容を組み立てる
-- 戻り値: lines, marks, links
local function build(doc, width)
    local index = require("rfc-browser.core.index")
    local entry = doc.meta or index.get(doc.number) or {}
    local lines, marks, links = {}, {}, {}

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

    local function field(label, value)
        if value == nil or value == "" then
            return
        end
        -- 長い値は折り返し、継続行を値の開始位置に揃える
        local chunks = util.wrap_text(tostring(value), math.max(width - LABEL_WIDTH, 1))
        for i, chunk in ipairs(chunks) do
            local line = (i == 1) and (("%-" .. LABEL_WIDTH .. "s%s"):format(label, chunk.text))
                or (string.rep(" ", LABEL_WIDTH) .. chunk.text)
            lines[#lines + 1] = line
            if i == 1 then
                marks[#marks + 1] = {
                    line = #lines,
                    col = 0,
                    end_col = math.min(#label, #line),
                    hl = "RfcBrowserMetaLabel",
                }
            end
        end
    end

    local function relation(label, numbers)
        if #numbers == 0 then
            return
        end

        local parts = {}
        local positions = {}
        local byte_pos = 1
        for i, number in ipairs(numbers) do
            if i > 1 then
                parts[#parts + 1] = ", "
                byte_pos = byte_pos + 2
            end
            local text = ("RFC %d"):format(number)
            positions[#positions + 1] = {
                start_byte = byte_pos,
                end_byte = byte_pos + #text - 1,
                number = number,
            }
            parts[#parts + 1] = text
            byte_pos = byte_pos + #text
        end

        -- 長い関連リストは折り返し、継続行を値の開始位置に揃える
        local chunks = util.wrap_text(table.concat(parts), math.max(width - LABEL_WIDTH, 1))
        for i, chunk in ipairs(chunks) do
            local line = (i == 1) and (("%-" .. LABEL_WIDTH .. "s%s"):format(label, chunk.text))
                or (string.rep(" ", LABEL_WIDTH) .. chunk.text)
            lines[#lines + 1] = line
            local line_no = #lines
            if i == 1 then
                marks[#marks + 1] = {
                    line = line_no,
                    col = 0,
                    end_col = math.min(#label, #line),
                    hl = "RfcBrowserMetaLabel",
                }
            end

            local chunk_start = chunk.start_byte
            local chunk_end = chunk.start_byte + #chunk.text - 1
            for _, position in ipairs(positions) do
                local first = math.max(position.start_byte, chunk_start)
                local last = math.min(position.end_byte, chunk_end)
                if first <= last then
                    links[#links + 1] = {
                        line = line_no,
                        start_col = LABEL_WIDTH + (first - chunk_start),
                        end_col = LABEL_WIDTH + (last - chunk_start + 1),
                        number = position.number,
                    }
                end
            end
        end
    end

    local title = title_of(doc)
    push(("RFC %d  %s"):format(doc.number, title), "RfcBrowserMetaTitle")

    field("Status", entry.status or entry.current_status)
    field("Stream", entry.stream)
    field("Published", entry.date)
    if entry.authors and #entry.authors > 0 then
        field("Authors", table.concat(entry.authors, ", "))
    end
    field("Area", entry.area)
    field("Working group", entry.wg)
    field("DOI", entry.doi)
    if entry.page_count and entry.page_count > 0 then
        field("Pages", tostring(entry.page_count))
    end
    field("Formats", formats_of(doc, entry))

    local related = index.related(doc.number)
    local has_related = #related.obsoletes > 0 or #related.updates > 0
        or #related.obsoleted_by > 0 or #related.updated_by > 0
    if has_related then
        push("")
        relation("Obsoletes", related.obsoletes)
        relation("Updates", related.updates)
        relation("Obsoleted by", related.obsoleted_by)
        relation("Updated by", related.updated_by)
    end

    -- index が未読み込みでメタデータが無い場合の案内
    if not index.is_ready() then
        push("")
        push("  Index metadata is not available yet.", "RfcBrowserMetaHint")
    end

    return lines, marks, links
end

-- カーソル下の関連RFCを返す
local function link_at(panel, line, col)
    for _, link in ipairs(panel.links) do
        if link.line == line and col >= link.start_col and col < link.end_col then
            return link
        end
    end
    return nil
end

-- パネルを閉じる
local function close(restore_focus)
    local panel = current
    current = nil
    if not panel then
        return
    end
    if panel.win and vim.api.nvim_win_is_valid(panel.win) then
        pcall(vim.api.nvim_win_close, panel.win, true)
    end
    if panel.buf and vim.api.nvim_buf_is_valid(panel.buf) then
        pcall(vim.api.nvim_buf_delete, panel.buf, { force = true })
    end
    footer_ui.close(panel.help)
    if restore_focus ~= false and panel.parent_win and vim.api.nvim_win_is_valid(panel.parent_win) then
        pcall(vim.api.nvim_set_current_win, panel.parent_win)
    end
end

M.close = close

-- メタデータパネルを開く
function M.open(viewer_state)
    if not viewer_state or not viewer_state.doc then
        return
    end
    close()

    local doc = viewer_state.doc
    local cols = vim.o.columns
    local rows = vim.o.lines - vim.o.cmdheight
    local width = math.min(math.max(math.floor(cols * 0.7), 50), 84)
    local lines, marks, links = build(doc, width)
    local max_height = math.max(math.min(rows - 6, 22), 3)
    local height = math.min(#lines, max_height)
    local row = math.max(math.floor((rows - (height + 4)) / 2), 0)
    local col = math.max(math.floor((cols - width) / 2), 0)

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].filetype = "rfc-meta"

    local parent_win = vim.api.nvim_get_current_win()
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        row = row,
        col = col,
        width = width,
        height = height,
        style = "minimal",
        border = "rounded",
        title = " RFC metadata ",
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

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false

    local namespace = vim.api.nvim_create_namespace("rfc-browser-meta")
    for _, mark in ipairs(marks) do
        pcall(vim.api.nvim_buf_set_extmark, buf, namespace, mark.line - 1, mark.col, {
            end_col = mark.end_col,
            hl_group = mark.hl,
            priority = 20,
        })
    end
    for _, link in ipairs(links) do
        pcall(vim.api.nvim_buf_set_extmark, buf, namespace, link.line - 1, link.start_col, {
            end_col = link.end_col,
            hl_group = "RfcBrowserMetaLink",
            priority = 30,
        })
    end

    local help = footer_ui.open({
        row = row + height + 2,
        col = col,
        width = width,
        height = 1,
        rows = {
            {
                { key = "g?", desc = "help" },
                { key = "<CR>", desc = "open RFC" },
                { key = "<Esc>/q", desc = "close" },
            },
        },
        zindex = z.MODAL_HELP,
    })

    local panel = {
        buf = buf,
        win = win,
        help = help,
        parent_win = parent_win,
        links = links,
        doc = doc,
    }
    current = panel

    local km = config.keys()
    local desc = config.descs()

    vim.keymap.set("n", km.follow, function()
        local cursor = vim.api.nvim_win_get_cursor(win)
        local link = link_at(panel, cursor[1], cursor[2])
        if not link then
            return
        end
        local number = link.number
        close()
        require("rfc-browser").open(number)
    end, { buffer = buf, nowait = true, desc = desc.follow })

    vim.keymap.set("n", km.help, function()
        require("rfc-browser.ui.help").toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })

    vim.keymap.set("n", "q", function()
        close()
    end, { buffer = buf, nowait = true, desc = "RFC: Close metadata" })

    vim.keymap.set("n", "<Esc>", function()
        close()
    end, { buffer = buf, nowait = true, desc = "RFC: Close metadata" })
end

-- テスト用に内容を組み立てる
function M._build(doc, width)
    return build(doc, width)
end

-- テスト用に表示中のパネルを返す
function M._current()
    return current
end

return M
