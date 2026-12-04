-- プレーンテキストRFCを整形して表示するレンダラ
local util = require("rfc-browser.util")
local TextRenderer = require("rfc-browser.render.text")

local M = {}

-- ページヘッダ・フッタ・改ページを除去する
local function strip_pages(raw)
    local result = {}
    local first_page = true

    for page in (raw .. "\f"):gmatch("(.-)\f") do
        local lines = util.split_lines(page)

        -- 先頭のページヘッダ（RFC番号・タイトル・日付の行）を落とす
        local removed_headers = 0
        while #lines > 0 and removed_headers < 2 do
            local line = lines[1]
            if line:match("^%s*$") then
                table.remove(lines, 1)
            elseif line:match("^RFC %d+") or line:match("^Internet%-Draft") then
                table.remove(lines, 1)
                removed_headers = removed_headers + 1
            else
                break
            end
        end

        -- 末尾のフッタ（[Page N] を含む行）を落とす
        while #lines > 0 do
            local line = lines[#lines]
            if line:match("^%s*$") or line:match("%[Page %d+%]%s*$") then
                table.remove(lines)
            else
                break
            end
        end

        -- ページをまたぐ余分な空行を詰める
        if not first_page and result[#result] == "" and lines[1] == "" then
            table.remove(lines, 1)
        end

        for _, line in ipairs(lines) do
            result[#result + 1] = line
        end
        first_page = false
    end

    return result
end

-- 見出し行かどうか判定する
-- 返り値: number, title, depth
local function match_heading(line)
    -- 数字だけの行（"69  decimal ..." など）を見出しにしないよう、
    -- 数字部分に必ず "." を含める
    local number, title = line:match("^(%d[%d%.]*)%s+(.+)$")
    if number and number:find("%.") then
        local depth = select(2, number:gsub("%.", ""))
        return (number:gsub("%.$", "")), title, depth
    end
    local label, appendix_title = line:match("^Appendix%s+([A-Z])%.%s+(.+)$")
    if label then
        return "appendix." .. label:lower(), "Appendix " .. label .. ".  " .. appendix_title, 0
    end
    return nil
end

-- ヘッダ情報を描画する
local function render_header(b, doc, meta)
    local title = meta.title or ("RFC " .. tostring(doc.number))
    b:start()
    b:append(title, { "heading1" })
    b:flush()

    local parts = { "RFC " .. tostring(doc.number) }
    if meta.status and meta.status ~= "" then
        parts[#parts + 1] = (meta.status:lower():gsub("(%a)([%w']*)", function(a, r)
            return a:upper() .. r
        end))
    end
    if meta.date then
        parts[#parts + 1] = meta.date
    end
    if meta.stream and meta.stream ~= "" then
        parts[#parts + 1] = meta.stream
    end
    b:start()
    b:append(table.concat(parts, "  ·  "), { "meta" })
    b:flush()

    if meta.authors and #meta.authors > 0 then
        b:start()
        b:append("Authors: " .. table.concat(meta.authors, ", "), { "meta" })
        b:flush()
    end
    b:blank()
end

-- doc.raw（TXT）をレンダリングする
function M.render(doc, opts)
    opts = opts or {}
    local meta = opts.meta or doc.meta or {}

    local b = TextRenderer.Builder.new()
    render_header(b, doc, meta)

    local lines = strip_pages(doc.raw or "")

    -- 先頭のページヘッダ（タイトル・著者・ステータス）を落とす
    local abstract_index, status_index, heading_index
    for i, line in ipairs(lines) do
        if line:match("^Abstract%s*$") then
            abstract_index = abstract_index or i
        elseif line:match("^Status of [Tt]his [Mm]emo") then
            status_index = status_index or i
        elseif match_heading(line) then
            heading_index = heading_index or i
        end
        if abstract_index and heading_index then
            break
        end
    end
    local start_index = abstract_index or status_index or heading_index
    if start_index and start_index > 1 then
        for _ = 1, start_index - 1 do
            table.remove(lines, 1)
        end
    end

    -- 余分な先頭・末尾の空行を落とす
    while #lines > 0 and lines[1]:match("^%s*$") do
        table.remove(lines, 1)
    end
    while #lines > 0 and lines[#lines]:match("^%s*$") do
        table.remove(lines)
    end

    local sections = {}
    for _, line in ipairs(lines) do
        local number, title, depth = match_heading(line)
        b:raw(line)
        if number then
            local line_no = b:line_no() - 1
            b.marks[#b.marks + 1] = {
                line = line_no,
                col = 0,
                end_col = #line,
                hl = "RfcBrowserHeading" .. tostring(math.min(depth + 1, 3)),
            }
            sections[#sections + 1] = {
                anchor = nil,
                number = number,
                title = title,
                depth = depth,
                line = line_no,
            }
        end
    end

    return {
        lines = b.lines,
        marks = b.marks,
        links = {},
        sections = sections,
        section_by_anchor = {},
    }
end

return M
