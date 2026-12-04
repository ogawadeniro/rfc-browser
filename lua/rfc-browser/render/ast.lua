-- RFC本文XML（xml2rfc v3）を描画しやすいASTへ変換する
local xml = require("rfc-browser.xml.parser")

local M = {}

-- 前方宣言
local parse_inlines
local parse_blocks

local function attr(node, name)
    return node and node.attrs and node.attrs[name] or nil
end

-- 文字列ノードを正規化する（改行や連続空白を1つに）
local function normalize_text(text)
    return (text:gsub("%s+", " "))
end

-- インライン要素を平坦なトークン列へ変換する
parse_inlines = function(node, out)
    out = out or {}
    for _, child in ipairs(node.children or {}) do
        if type(child) == "string" then
            out[#out + 1] = { type = "text", text = normalize_text(child) }
        elseif xml.is_element(child) then
            local name = child.name
            if name == "em" or name == "strong" or name == "tt" or name == "spanx"
                or name == "u" or name == "sub" or name == "sup" or name == "contact"
            then
                local children = {}
                parse_inlines(child, children)
                out[#out + 1] = { type = "style", style = name, children = children }
            elseif name == "bcp14" then
                -- BCP14 キーワードは強調として扱う
                local children = {}
                parse_inlines(child, children)
                out[#out + 1] = { type = "style", style = "strong", children = children }
            elseif name == "xref" then
                local children = {}
                parse_inlines(child, children)
                out[#out + 1] = {
                    type = "xref",
                    target = attr(child, "target"),
                    children = #children > 0 and children or nil,
                }
            elseif name == "eref" then
                local children = {}
                parse_inlines(child, children)
                out[#out + 1] = {
                    type = "eref",
                    target = attr(child, "target"),
                    children = #children > 0 and children or nil,
                }
            elseif name == "br" then
                out[#out + 1] = { type = "br" }
            else
                -- 未知のインライン要素は中身を展開する
                parse_inlines(child, out)
            end
        end
    end
    return out
end

-- リスト（ul / ol）を解析する
local function parse_list(node, ordered)
    local items = {}
    for _, li in ipairs(node.children or {}) do
        if xml.is_element(li) and li.name == "li" then
            local blocks = {}
            local has_block = false
            for _, child in ipairs(li.children or {}) do
                if xml.is_element(child) and (child.name == "t" or child.name == "ul"
                    or child.name == "ol" or child.name == "dl")
                then
                    has_block = true
                    break
                end
            end
            if has_block then
                parse_blocks(li, blocks)
            else
                blocks[1] = { type = "para", inlines = parse_inlines(li) }
            end
            items[#items + 1] = blocks
        end
    end
    return { type = "list", ordered = ordered, items = items }
end

-- 定義リスト（dl）を解析する
local function parse_dl(node)
    local entries = {}
    local current = nil
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            if child.name == "dt" then
                current = { term = parse_inlines(child), def = {} }
                entries[#entries + 1] = current
            elseif child.name == "dd" then
                if not current then
                    current = { term = {}, def = {} }
                    entries[#entries + 1] = current
                end
                parse_blocks(child, current.def)
            end
        end
    end
    return { type = "dl", entries = entries }
end

-- 図（figure / artwork）を解析する
local function parse_figure(node)
    local title = nil
    local artwork = ""
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            if child.name == "name" then
                title = xml.trimmed_text(child)
            elseif child.name == "artwork" then
                artwork = artwork .. xml.text(child)
            end
        end
    end
    -- 先頭・末尾の余分な改行を落とす
    artwork = artwork:gsub("^%s*\n", ""):gsub("\n%s*$", "")
    return { type = "figure", title = title, text = artwork }
end

-- 表のセルを解析する
local function parse_cell(cell)
    local inlines = {}
    local t = xml.child(cell, "t")
    if t then
        parse_inlines(t, inlines)
    else
        parse_inlines(cell, inlines)
    end
    -- 前後の空白を落とす
    while inlines[1] and inlines[1].type == "text" do
        inlines[1].text = inlines[1].text:gsub("^%s+", "")
        if inlines[1].text == "" then
            table.remove(inlines, 1)
        else
            break
        end
    end
    while inlines[#inlines] and inlines[#inlines].type == "text" do
        local last = inlines[#inlines]
        last.text = last.text:gsub("%s+$", "")
        if last.text == "" then
            table.remove(inlines)
        else
            break
        end
    end
    return { header = cell.name == "th", inlines = inlines }
end

-- 表（table）を解析する
local function parse_table(node)
    local rows = {}

    local function add_rows(container)
        for _, child in ipairs(container.children or {}) do
            if xml.is_element(child) then
                if child.name == "tr" then
                    local row = {}
                    for _, cell in ipairs(child.children or {}) do
                        if xml.is_element(cell) and (cell.name == "th" or cell.name == "td") then
                            row[#row + 1] = parse_cell(cell)
                        end
                    end
                    rows[#rows + 1] = row
                elseif child.name == "thead" or child.name == "tbody" or child.name == "tfoot" then
                    add_rows(child)
                end
            end
        end
    end

    add_rows(node)

    local title = nil
    local name = xml.child(node, "name")
    if name then
        title = xml.trimmed_text(name)
    end

    return { type = "table", title = title, rows = rows }
end

-- ブロック要素を解析する
parse_blocks = function(node, blocks)
    blocks = blocks or {}
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            local name = child.name
            if name == "t" then
                blocks[#blocks + 1] = { type = "para", inlines = parse_inlines(child) }
            elseif name == "ul" then
                blocks[#blocks + 1] = parse_list(child, false)
            elseif name == "ol" then
                blocks[#blocks + 1] = parse_list(child, true)
            elseif name == "dl" then
                blocks[#blocks + 1] = parse_dl(child)
            elseif name == "figure" then
                blocks[#blocks + 1] = parse_figure(child)
            elseif name == "table" then
                blocks[#blocks + 1] = parse_table(child)
            elseif name == "sourcecode" then
                blocks[#blocks + 1] = { type = "code", text = xml.text(child) }
            elseif name == "artwork" then
                blocks[#blocks + 1] = parse_figure({ children = { child } })
            elseif name == "blockquote" then
                blocks[#blocks + 1] = { type = "quote", blocks = parse_blocks(child) }
            elseif name == "aside" then
                blocks[#blocks + 1] = { type = "quote", blocks = parse_blocks(child) }
            end
            -- title / name / section / references は呼び出し側で扱う
        end
    end
    return blocks
end

-- pn 属性からセクション番号を取り出す
local function number_from_pn(node)
    local pn = attr(node, "pn")
    if not pn then
        return nil
    end
    return pn:match("^section%-(.+)$")
end

-- セクションを再帰的に解析する
local function parse_section(node, depth)
    local title_node = xml.child(node, "title") or xml.child(node, "name")
    local title = title_node and xml.trimmed_text(title_node) or ""
    local numbered = attr(node, "numbered") ~= "false"

    local section = {
        type = "section",
        anchor = attr(node, "anchor"),
        title = title,
        number = number_from_pn(node),
        numbered = numbered,
        toc = attr(node, "toc") ~= "exclude",
        depth = depth,
        blocks = {},
        sections = {},
    }

    parse_blocks(node, section.blocks)

    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) and child.name == "section" then
            section.sections[#section.sections + 1] = parse_section(child, depth + 1)
        end
    end

    return section
end

-- 参照エントリ1件を解析する
local function parse_citation(node)
    local front = xml.child(node, "front")
    local title = nil
    local authors = {}
    local year, month = nil, nil
    if front then
        local title_node = xml.child(front, "title")
        title = title_node and xml.trimmed_text(title_node) or nil
        for _, author in ipairs(xml.children(front, "author")) do
            local name = attr(author, "fullname")
            if not name or name == "" then
                local initials = attr(author, "initials") or ""
                local surname = attr(author, "surname") or ""
                name = (initials .. " " .. surname):gsub("^%s+", ""):gsub("%s+$", "")
            end
            if name ~= "" then
                authors[#authors + 1] = name
            end
        end
        local date = xml.child(front, "date")
        if date then
            year = attr(date, "year")
            month = attr(date, "month")
        end
    end

    local series = {}
    for _, info in ipairs(xml.children(node, "seriesInfo")) do
        series[#series + 1] = {
            name = attr(info, "name"),
            value = attr(info, "value"),
        }
    end

    return {
        type = "citation",
        label = attr(node, "anchor") or attr(node, "derivedAnchor"),
        target = attr(node, "target"),
        title = title,
        authors = authors,
        year = year,
        month = month,
        series = series,
    }
end

-- references 要素を解析してセクション風の構造を返す
local function parse_references(node, depth)
    local name_node = xml.child(node, "name")
    local section = {
        type = "section",
        anchor = attr(node, "anchor"),
        title = name_node and xml.trimmed_text(name_node) or "References",
        number = number_from_pn(node),
        numbered = true,
        toc = true,
        depth = depth,
        blocks = {},
        sections = {},
    }

    local entries = {}
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            if child.name == "reference" then
                entries[#entries + 1] = parse_citation(child)
            elseif child.name == "references" then
                section.sections[#section.sections + 1] = parse_references(child, depth + 1)
            elseif child.name == "t" then
                -- 説明文があればそのまま描画する
                section.blocks[#section.blocks + 1] = {
                    type = "para",
                    inlines = parse_inlines(child),
                }
            end
        end
    end

    if #entries > 0 then
        section.blocks[#section.blocks + 1] = { type = "citations", entries = entries }
    end

    return section
end

-- 番号が無いセクションに連番を振る
local function assign_numbers(sections, prefix)
    local counter = 0
    for _, section in ipairs(sections) do
        if section.numbered then
            counter = counter + 1
            if not section.number then
                section.number = prefix and (prefix .. "." .. counter) or tostring(counter)
            end
            assign_numbers(section.sections, section.number)
        else
            assign_numbers(section.sections, prefix)
        end
    end
end

-- front 要素を解析する
local function parse_front(front)
    local out = {
        title = "",
        authors = {},
        sections = {},
        abstract = {},
    }
    if not front then
        return out
    end

    local title_node = xml.child(front, "title")
    out.title = title_node and xml.trimmed_text(title_node) or ""

    for _, author in ipairs(xml.children(front, "author")) do
        local name = attr(author, "fullname")
        if not name or name == "" then
            local initials = attr(author, "initials") or ""
            local surname = attr(author, "surname") or ""
            name = (initials .. " " .. surname):gsub("^%s+", ""):gsub("%s+$", "")
        end
        if name ~= "" then
            out.authors[#out.authors + 1] = name
        end
    end

    local date = xml.child(front, "date")
    if date then
        out.year = attr(date, "year")
        out.month = attr(date, "month")
        out.day = attr(date, "day")
    end

    out.series = {}
    for _, info in ipairs(xml.children(front, "seriesInfo")) do
        out.series[#out.series + 1] = {
            name = attr(info, "name"),
            value = attr(info, "value"),
        }
    end

    local area = xml.child(front, "area")
    out.area = area and xml.trimmed_text(area) or nil
    local wg = xml.child(front, "workgroup")
    out.workgroup = wg and xml.trimmed_text(wg) or nil

    local abstract = xml.child(front, "abstract")
    if abstract then
        out.abstract = parse_blocks(abstract)
    end

    -- status-of-memo / copyright などのボイラープレート
    for _, child in ipairs(front.children or {}) do
        if xml.is_element(child) and child.name == "section" then
            out.sections[#out.sections + 1] = parse_section(child, 1)
        end
    end

    return out
end

-- RFC XML 全体を解析してASTを返す
function M.parse(root)
    if not xml.is_element(root) or root.name ~= "rfc" then
        error("rfc element not found")
    end

    local doc = {
        number = tonumber(attr(root, "number")),
        lang = attr(root, "xml:lang"),
        toc_depth = tonumber(attr(root, "tocDepth")) or 99,
        front = parse_front(xml.child(root, "front")),
        sections = {},
        back_references = {},
        back_sections = {},
        displayrefs = {},
    }

    -- middle 配下の本文章節
    local middle = xml.child(root, "middle")
    if middle then
        for _, child in ipairs(middle.children or {}) do
            if xml.is_element(child) and child.name == "section" then
                doc.sections[#doc.sections + 1] = parse_section(child, 1)
            end
        end
    end

    -- back 配下の参照と付録
    local back = xml.child(root, "back")
    if back then
        for _, child in ipairs(back.children or {}) do
            if xml.is_element(child) then
                if child.name == "references" then
                    doc.back_references[#doc.back_references + 1] = parse_references(child, 1)
                elseif child.name == "section" then
                    doc.back_sections[#doc.back_sections + 1] = parse_section(child, 1)
                elseif child.name == "displayreference" then
                    local target = attr(child, "target")
                    local to = attr(child, "to")
                    if target and to then
                        doc.displayrefs[target] = to
                    end
                end
            end
        end
    end

    -- 参照の表示名（displayreference）を適用する
    local function apply_display_labels(sections)
        for _, section in ipairs(sections) do
            for _, block in ipairs(section.blocks) do
                if block.type == "citations" then
                    for _, entry in ipairs(block.entries) do
                        entry.display_label = doc.displayrefs[entry.label] or entry.label
                    end
                end
            end
            apply_display_labels(section.sections)
        end
    end
    apply_display_labels(doc.back_references)
    apply_display_labels(doc.back_sections)

    -- 番号の補完
    assign_numbers(doc.sections, nil)
    assign_numbers(doc.back_references, nil)
    assign_numbers(doc.back_sections, nil)

    return doc
end

return M
