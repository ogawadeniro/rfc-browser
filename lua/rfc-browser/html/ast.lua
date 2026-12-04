-- RFC HTML本文を、XML本文と同じ描画用ASTへ変換する
local xml = require("rfc-browser.xml.parser")

local M = {}

-- 前方宣言
local parse_inlines
local parse_blocks
local parse_section
local collect_sections

-- 属性を取り出す
local function attr(node, name)
    return node and node.attrs and node.attrs[name] or nil
end

-- class 属性に指定名が含まれるか
local function has_class(node, name)
    local class = attr(node, "class") or ""
    return (" " .. class .. " "):find(" " .. name .. " ", 1, true) ~= nil
end

-- 空白を整える（インライン用）
local function normalize_text(text)
    return (tostring(text):gsub("%s+", " "))
end

-- 要素配下の生テキストを取り出す（pre 用）
local function raw_text(node)
    if type(node) == "string" then
        return node
    end
    if not node then
        return ""
    end
    local parts = {}
    for _, child in ipairs(node.children or {}) do
        if type(child) == "string" then
            parts[#parts + 1] = child
        elseif xml.is_element(child) then
            if child.name == "br" then
                parts[#parts + 1] = "\n"
            elseif child.name ~= "script" and child.name ~= "style" then
                parts[#parts + 1] = raw_text(child)
            end
        end
    end
    return table.concat(parts)
end

-- 最初に見つかった子要素を返す
local function first_child(node, names)
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) and names[child.name] then
            return child
        end
    end
end

-- class 名で子孫を集める
local function collect_by_class(node, class, out)
    out = out or {}
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) then
            if has_class(child, class) then
                out[#out + 1] = child
            end
            collect_by_class(child, class, out)
        end
    end
    return out
end

-- id で要素を探す
local function find_by_id(node, id)
    if not node or type(node) == "string" then
        return nil
    end
    if attr(node, "id") == id then
        return node
    end
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            local found = find_by_id(child, id)
            if found then
                return found
            end
        end
    end
    return nil
end

-- インライン要素をASTへ変換する
parse_inlines = function(node, out)
    out = out or {}
    for _, child in ipairs(node and node.children or {}) do
        if type(child) == "string" then
            local text = normalize_text(child)
            if text ~= "" then
                out[#out + 1] = { type = "text", text = text }
            end
        elseif xml.is_element(child) then
            local name = child.name
            if not has_class(child, "pilcrow")
                and not has_class(child, "selfRef")
                and not has_class(child, "toplink")
                and not has_class(child, "iref")
                and not has_class(child, "break")
                and name ~= "script"
                and name ~= "style"
                and name ~= "meta"
                and name ~= "link"
            then
                if name == "a" then
                    local href = attr(child, "href")
                    local children = parse_inlines(child)
                    if #children > 0 then
                        if href and href:sub(1, 1) == "#" then
                            out[#out + 1] = {
                                type = "xref",
                                target = href:sub(2),
                                children = children,
                            }
                        elseif href and (href:match("^https?://") or href:match("^mailto:")) then
                            out[#out + 1] = {
                                type = "eref",
                                target = href,
                                children = children,
                            }
                        else
                            for _, inline in ipairs(children) do
                                out[#out + 1] = inline
                            end
                        end
                    end
                elseif name == "br" then
                    out[#out + 1] = { type = "br" }
                elseif name == "img" then
                    local alt = attr(child, "alt")
                    if alt and alt ~= "" then
                        out[#out + 1] = { type = "text", text = alt }
                    end
                else
                    local style = name
                    if name == "em" or name == "i" then
                        style = "emph"
                    elseif name == "strong" or name == "b" then
                        style = "strong"
                    elseif name == "code" or name == "tt" then
                        style = "code"
                    elseif name == "u" then
                        style = "underline"
                    elseif name == "span" and has_class(child, "bcp14") then
                        style = "strong"
                    elseif name ~= "span" and name ~= "sup" and name ~= "sub" and name ~= "time" then
                        style = nil
                    end

                    local children = parse_inlines(child)
                    if style then
                        out[#out + 1] = { type = "style", style = style, children = children }
                    else
                        for _, inline in ipairs(children) do
                            out[#out + 1] = inline
                        end
                    end
                end
            end
        end
    end
    return out
end

-- 段落を作る
local function para_from(node)
    local inlines = parse_inlines(node)
    if #inlines == 0 then
        return nil
    end
    return { type = "para", inlines = inlines }
end

-- ブロック要素を含むか
local function has_block_child(node)
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) then
            local name = child.name
            if name == "p" or name == "ul" or name == "ol" or name == "dl"
                or name == "pre" or name == "table" or name == "blockquote"
                or name == "aside" or name == "figure" or name == "div"
            then
                return true
            end
        end
    end
    return false
end

-- リストを解析する
local function parse_list(node, ordered)
    local items = {}
    for _, li in ipairs(node.children or {}) do
        if xml.is_element(li) and li.name == "li" then
            local blocks = {}
            if has_block_child(li) then
                parse_blocks(li, blocks)
            else
                local para = para_from(li)
                if para then
                    blocks[#blocks + 1] = para
                end
            end
            items[#items + 1] = blocks
        end
    end
    return { type = "list", ordered = ordered, items = items }
end

-- 定義リストを解析する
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
                if has_block_child(child) then
                    parse_blocks(child, current.def)
                else
                    local para = para_from(child)
                    if para then
                        current.def[#current.def + 1] = para
                    end
                end
            end
        end
    end
    return { type = "dl", entries = entries }
end

-- 表のセルを解析する
local function parse_cell(cell)
    return {
        header = cell.name == "th",
        inlines = parse_inlines(cell),
    }
end

-- 表を解析する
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

    local caption = first_child(node, { caption = true })
    return {
        type = "table",
        title = caption and xml.trimmed_text(caption) or nil,
        rows = rows,
    }
end

-- 図（pre）を解析する
local function parse_pre(node)
    local text = raw_text(node)
    text = text:gsub("^%s*\n", ""):gsub("\n%s*$", "")
    return { type = "figure", title = nil, text = text }
end

-- 参考文献の引用を作る
local MONTHS = {
    ["01"] = "January",
    ["02"] = "February",
    ["03"] = "March",
    ["04"] = "April",
    ["05"] = "May",
    ["06"] = "June",
    ["07"] = "July",
    ["08"] = "August",
    ["09"] = "September",
    ["10"] = "October",
    ["11"] = "November",
    ["12"] = "December",
}

local function parse_citation(dt, dd)
    local label = xml.trimmed_text(dt):gsub("^%[", ""):gsub("%]$", "")
    local authors = {}
    for _, author in ipairs(collect_by_class(dd, "refAuthor")) do
        local name = xml.trimmed_text(author):gsub(",%s*$", "")
        if name ~= "" then
            authors[#authors + 1] = name
        end
    end

    local title_node = collect_by_class(dd, "refTitle")[1]
    local title = title_node and xml.trimmed_text(title_node) or nil
    if title then
        title = title:gsub('^"', ""):gsub('"$', "")
    end

    local year, month = nil, nil
    local date_node = first_child(dd, { time = true })
    if date_node then
        local datetime = attr(date_node, "datetime") or ""
        local y, m = datetime:match("^(%d%d%d%d)%-(%d%d)")
        if y then
            year = y
            month = MONTHS[m]
        end
    end

    return {
        type = "citation",
        label = label,
        target = nil,
        title = title,
        authors = authors,
        year = year,
        month = month,
        series = {},
    }
end

local function parse_references(node)
    local entries = {}
    local current = nil
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            if child.name == "dt" then
                current = child
            elseif child.name == "dd" and current then
                entries[#entries + 1] = parse_citation(current, child)
                current = nil
            end
        end
    end
    return { type = "citations", entries = entries }
end

-- ブロック要素を解析する
parse_blocks = function(node, blocks)
    blocks = blocks or {}
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) then
            local name = child.name
            if name == "p" and not has_class(child, "pilcrow") then
                local para = para_from(child)
                if para then
                    blocks[#blocks + 1] = para
                end
            elseif name == "ul" and not has_class(child, "toc") then
                blocks[#blocks + 1] = parse_list(child, false)
            elseif name == "ol" and not has_class(child, "toc") then
                blocks[#blocks + 1] = parse_list(child, true)
            elseif name == "dl" then
                if has_class(child, "references") then
                    local refs = parse_references(child)
                    if #refs.entries > 0 then
                        blocks[#blocks + 1] = refs
                    else
                        blocks[#blocks + 1] = parse_dl(child)
                    end
                elseif not has_class(child, "identifiers") then
                    blocks[#blocks + 1] = parse_dl(child)
                end
            elseif name == "pre" then
                blocks[#blocks + 1] = parse_pre(child)
            elseif name == "table" then
                if not has_class(child, "ears") then
                    blocks[#blocks + 1] = parse_table(child)
                end
            elseif name == "blockquote" or name == "aside" then
                blocks[#blocks + 1] = { type = "quote", blocks = parse_blocks(child) }
            elseif name == "div" then
                parse_blocks(child, blocks)
            elseif name == "figure" then
                local pre = first_child(child, { pre = true })
                if pre then
                    blocks[#blocks + 1] = parse_pre(pre)
                else
                    parse_blocks(child, blocks)
                end
            end
        end
    end
    return blocks
end

-- セクション番号とタイトルを取り出す
local function section_heading(node)
    local heading = first_child(node, {
        h1 = true,
        h2 = true,
        h3 = true,
        h4 = true,
        h5 = true,
        h6 = true,
    })
    if not heading then
        return nil, nil
    end

    local name_node = collect_by_class(heading, "section-name")[1]
    local number_node = collect_by_class(heading, "section-number")[1]
    local title = name_node and xml.trimmed_text(name_node) or nil
    local number = number_node and xml.trimmed_text(number_node):gsub("%.$", "") or nil
    if not title then
        title = xml.trimmed_text(heading)
        if number and number ~= "" then
            title = title:gsub("^" .. vim.pesc(number) .. "%.?%s*", "")
        end
    end
    return title, number
end

-- セクション内の div id をアンカー候補として集める
local function collect_div_aliases(node, out)
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) then
            if child.name == "div" then
                local id = attr(child, "id")
                if id and id ~= "content" and id ~= "toc" then
                    out[#out + 1] = id
                end
                collect_div_aliases(child, out)
            elseif child.name ~= "section" then
                collect_div_aliases(child, out)
            end
        end
    end
end

-- セクションを解析する
parse_section = function(node, depth, aliases)
    local title, number = section_heading(node)
    local section_aliases = vim.list_extend({}, aliases or {})
    collect_div_aliases(node, section_aliases)
    local section = {
        type = "section",
        anchor = attr(node, "id"),
        aliases = section_aliases,
        title = title or "",
        number = number,
        numbered = number ~= nil,
        toc = true,
        depth = depth,
        blocks = {},
        sections = {},
    }
    parse_blocks(node, section.blocks)
    collect_sections(node, depth + 1, section.sections, {}, nil)
    return section
end

-- pre 要素のテキストを集める（HTML化テキスト用）
local function collect_pres(node, out)
    if not node or type(node) == "string" then
        return
    end
    if node.name == "pre" then
        out[#out + 1] = raw_text(node)
        return
    end
    for _, child in ipairs(node.children or {}) do
        if xml.is_element(child) then
            collect_pres(child, out)
        end
    end
end

-- セクションを再帰的に集める
collect_sections = function(node, depth, out, aliases, front)
    for _, child in ipairs(node and node.children or {}) do
        if xml.is_element(child) then
            if child.name == "section" then
                local id = attr(child, "id") or ""
                if id == "section-abstract" then
                    if front then
                        front.abstract = parse_blocks(child)
                    end
                elseif id:match("^section%-boilerplate") then
                    if front then
                        front.sections[#front.sections + 1] = parse_section(child, 1, aliases)
                    end
                elseif not id:match("^section%-toc") then
                    out[#out + 1] = parse_section(child, depth, aliases)
                end
            elseif child.name == "div" or child.name == "main" then
                local next_aliases = aliases
                local id = attr(child, "id")
                if id and id ~= "content" and id ~= "toc" then
                    next_aliases = vim.list_extend({}, aliases or {})
                    next_aliases[#next_aliases + 1] = id
                end
                collect_sections(child, depth, out, next_aliases, front)
            end
        end
    end
end

-- タグをXMLパーサで読める形へ整える
local function prepare_html(html)
    local body_start = html:find("<body", 1, true)
    local body_end = html:find("</body>", 1, true)
    local body
    if body_start then
        body = html:sub(body_start, body_end and (body_end + 6) or #html)
    else
        -- <body> がないHTML化テキストでも、複数の <pre> を拾えるように包む
        body = "<body>" .. html .. "</body>"
    end

    body = body:gsub("<!%-%-.-%-%->", "")
    body = body:gsub("<script[^>]*>.-</script%s*>", "")
    body = body:gsub("<style[^>]*>.-</style%s*>", "")

    -- HTMLの空要素を自己終了タグへ変換する
    for _, tag in ipairs({
        "area",
        "base",
        "br",
        "col",
        "embed",
        "hr",
        "img",
        "input",
        "link",
        "meta",
        "param",
        "source",
        "track",
        "wbr",
    }) do
        body = body:gsub("<(" .. tag .. ")([^>]*)>", function(name, attrs)
            if attrs:sub(-1) == "/" then
                return "<" .. name .. attrs .. ">"
            end
            return "<" .. name .. attrs .. "/>"
        end)
    end
    return body
end

-- HTML文字列をASTへ変換する
function M.parse(html, meta)
    local root = xml.parse(prepare_html(html))
    if not root then
        error("Failed to parse HTML")
    end

    local doc = {
        number = meta and meta.number or nil,
        toc_depth = 99,
        front = {
            title = meta and meta.title or "",
            authors = meta and meta.authors or {},
            year = meta and meta.year or nil,
            month = meta and meta.month or nil,
            date = meta and meta.date or nil,
            abstract = {},
            sections = {},
        },
        sections = {},
        back_references = {},
        back_sections = {},
        displayrefs = {},
    }

    -- h1#title からタイトルを補完する
    if not doc.front.title or doc.front.title == "" then
        local title_node = find_by_id(root, "title")
        if title_node then
            doc.front.title = xml.trimmed_text(title_node)
        end
    end

    collect_sections(root, 1, doc.sections, {}, doc.front)
    if #doc.sections == 0 then
        -- 古いRFCのHTMLは <pre> だけのHTML化テキストになっている
        local pres = {}
        collect_pres(root, pres)
        local text = table.concat(pres, "\n"):gsub("^%s*\n", ""):gsub("\n%s*$", "")
        if text ~= "" then
            doc.preformatted_text = text
            return doc
        end
        error("No sections found in HTML")
    end
    return doc
end

return M
