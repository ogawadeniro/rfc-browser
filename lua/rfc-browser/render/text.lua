-- ASTをテキスト行とextmarkへレンダリングする
local util = require("rfc-browser.util")

local M = {}

-- スタイル名 → ハイライトグループ
local HL = {
    heading1 = "RfcBrowserHeading1",
    heading2 = "RfcBrowserHeading2",
    heading3 = "RfcBrowserHeading3",
    meta = "RfcBrowserMeta",
    link = "RfcBrowserLink",
    emph = "RfcBrowserEmph",
    strong = "RfcBrowserStrong",
    code = "RfcBrowserCode",
    underline = "RfcBrowserUnderline",
}

-- 行とextmarkを組み立てるビルダー
local Builder = {}
Builder.__index = Builder
M.Builder = Builder

function Builder.new()
    return setmetatable({
        lines = {},
        marks = {},
        links = {},
        cur = nil,
        cur_w = 0,
    }, Builder)
end

-- 現在の行番号（1始まり）
function Builder:line_no()
    return #self.lines + 1
end

-- テキスト中の RFC 参照をリンクとして登録する
local function add_text_links(self, text, base)
    local line = self:line_no()
    local init = 1
    while true do
        local start_pos, end_pos = text:find("%f[%a][Rr][Ff][Cc]%s*%d+%f[%W]", init)
        if not start_pos then
            break
        end
        local s = base + start_pos - 1
        local e = base + end_pos
        -- 既存のリンクと重ならないようにする
        local overlap = false
        for _, link in ipairs(self.links) do
            if link.line == line and s < link.end_col and link.col < e then
                overlap = true
                break
            end
        end
        if not overlap then
            self:mark(s, e, nil, {
                kind = "link",
                target = text:sub(start_pos, end_pos),
                external = false,
            })
        end
        init = end_pos + 1
    end
end

-- 現在行を確定して次の行へ
function Builder:flush()
    if self.cur ~= nil then
        add_text_links(self, self.cur, 0)
        self.lines[#self.lines + 1] = self.cur
        self.cur = nil
        self.cur_w = 0
    end
end

-- 空行を入れる
function Builder:blank()
    self:flush()
    if #self.lines == 0 or self.lines[#self.lines] ~= "" then
        self.lines[#self.lines + 1] = ""
    end
end

-- 指定した接頭辞で新しい行を開始する
function Builder:start(prefix)
    self:flush()
    self.cur = prefix or ""
    self.cur_w = util.display_width(self.cur)
end

-- 行末にテキストを追記する
function Builder:append(text, styles, link, external)
    if text == "" then
        return #(self.cur or ""), #(self.cur or "")
    end
    if self.cur == nil then
        self.cur = ""
        self.cur_w = 0
    end
    local s = #self.cur
    self.cur = self.cur .. text
    local e = #self.cur
    for _, style in ipairs(styles or {}) do
        self:mark(s, e, HL[style] or style)
    end
    if link then
        self:mark(s, e, nil, { kind = "link", target = link, external = external or false })
    end
    self.cur_w = self.cur_w + util.display_width(text)
    return s, e
end

-- extmarkを登録する
function Builder:mark(s, e, hl, user_data)
    local line = self:line_no()
    if hl then
        self.marks[#self.marks + 1] = {
            line = line,
            col = s,
            end_col = e,
            hl = hl,
        }
    end
    if user_data then
        self.links[#self.links + 1] = {
            line = line,
            col = s,
            end_col = e,
            user_data = user_data,
        }
    end
end

-- 1行をそのまま追加する（artwork / code 用）
function Builder:raw(text, style)
    self:flush()
    local line = self:line_no()
    self.lines[#self.lines + 1] = text
    if style and text ~= "" then
        self.marks[#self.marks + 1] = {
            line = line,
            col = 0,
            end_col = #text,
            hl = style,
        }
    end
end

-- インライン要素をトークン列へ平坦化する
local function flatten(inlines, styles, out, link, external, ctx)
    styles = styles or {}
    out = out or {}
    for _, node in ipairs(inlines or {}) do
        if node.type == "text" then
            out[#out + 1] = {
                text = node.text,
                styles = styles,
                link = link,
                external = external,
            }
        elseif node.type == "style" then
            local next_styles = vim.list_extend({}, styles)
            next_styles[#next_styles + 1] = node.style
            flatten(node.children, next_styles, out, link, external, ctx)
        elseif node.type == "xref" then
            if node.children then
                flatten(node.children, styles, out, node.target, false, ctx)
            else
                local label = tostring(node.target)
                local target = ctx and ctx.labels and ctx.labels[node.target]
                if target then
                    if target.kind == "reference" then
                        label = "[" .. target.label .. "]"
                    elseif target.number then
                        local appendix = target.number:match("^appendix%.(.+)$")
                        if appendix then
                            label = "Appendix " .. appendix:upper()
                        else
                            label = "Section " .. target.number
                        end
                    else
                        label = target.title
                    end
                end
                out[#out + 1] = {
                    text = label,
                    styles = styles,
                    link = node.target,
                    external = false,
                }
            end
        elseif node.type == "eref" then
            if node.children then
                flatten(node.children, styles, out, node.target, true, ctx)
            else
                out[#out + 1] = {
                    text = node.target or "",
                    styles = styles,
                    link = node.target,
                    external = true,
                }
            end
        elseif node.type == "br" then
            out[#out + 1] = { br = true }
        end
    end
    return out
end

-- トークン列を単語単位に分割する（元の空白の有無を保持する）
local function split_words(tokens)
    local words = {}
    local sep = false
    for _, token in ipairs(tokens) do
        if token.br then
            words[#words + 1] = { br = true }
            sep = false
        else
            local text = token.text or ""
            local pos = 1
            while pos <= #text do
                local s, e = text:find("%s+", pos)
                if not s then
                    local word = text:sub(pos)
                    if word ~= "" then
                        words[#words + 1] = {
                            text = word,
                            space_before = sep and #words > 0,
                            styles = token.styles,
                            link = token.link,
                            external = token.external,
                        }
                    end
                    sep = false
                    break
                end
                if s > pos then
                    words[#words + 1] = {
                        text = text:sub(pos, s - 1),
                        space_before = sep and #words > 0,
                        styles = token.styles,
                        link = token.link,
                        external = token.external,
                    }
                end
                sep = true
                pos = e + 1
            end
        end
    end
    return words
end

-- 段落を折り返して描画する
local function render_para(b, inlines, width, indent, marker, ctx)
    indent = indent or ""
    local words = split_words(flatten(inlines, nil, nil, nil, nil, ctx))
    local base = indent
    local cont = base .. string.rep(" ", util.display_width(marker or ""))
    b:start(base .. (marker or ""))
    local content_start = b.cur_w

    for _, word in ipairs(words) do
        if word.br then
            b:flush()
            b:start(cont)
            content_start = b.cur_w
        else
            local word_w = util.display_width(word.text)
            local has_content = b.cur_w > content_start
            local space = (has_content and word.space_before) and 1 or 0

            -- 行に収まらなければ折り返す（接着された句読点は切らない）
            if has_content and word.space_before and b.cur_w + space + word_w > width then
                b:flush()
                b:start(cont)
                content_start = b.cur_w
                space = 0
                has_content = false
            end

            if word_w > width - b.cur_w then
                -- 単語単体で幅を超える場合は表示幅で分割する
                local chunks = util.split_by_width(word.text, math.max(width - b.cur_w, 1))
                for ci, chunk in ipairs(chunks) do
                    if ci > 1 then
                        b:flush()
                        b:start(cont)
                    end
                    b:append(chunk, word.styles, word.link, word.external)
                end
            else
                if space == 1 then
                    b:append(" ")
                end
                b:append(word.text, word.styles, word.link, word.external)
            end
        end
    end
    b:flush()
end

-- インライン列を折り返さずに追記する（表のセル用）
local function append_inlines(b, inlines, ctx)
    for _, token in ipairs(flatten(inlines, nil, nil, nil, nil, ctx)) do
        if token.br then
            b:append(" ")
        else
            b:append(token.text, token.styles, token.link, token.external)
        end
    end
end

-- インライン列のプレーンテキストを返す
local function plain_text(inlines, ctx)
    local parts = {}
    for _, token in ipairs(flatten(inlines, nil, nil, nil, nil, ctx)) do
        if not token.br then
            parts[#parts + 1] = token.text
        end
    end
    return table.concat(parts)
end

-- ブロックを再帰的に描画する
local render_block

-- リストを描画する
local function render_list(b, block, ctx, indent)
    indent = indent or ""
    for i, item in ipairs(block.items) do
        local marker = block.ordered and (i .. ". ") or "- "
        local first = item[1]
        if first and first.type == "para" then
            render_para(b, first.inlines, ctx.width, indent, marker, ctx)
            local cont = indent .. string.rep(" ", util.display_width(marker))
            for j = 2, #item do
                render_block(b, item[j], ctx, cont)
            end
        else
            b:start(indent .. marker)
            b:flush()
            for _, child in ipairs(item) do
                render_block(b, child, ctx, indent .. "  ")
            end
        end
    end
    b:blank()
end

-- 定義リストを描画する
local function render_dl(b, block, ctx, indent)
    indent = indent or ""
    for _, entry in ipairs(block.entries) do
        -- 定義語は強調表示する
        local term_inlines = {
            { type = "style", style = "strong", children = entry.term },
        }
        render_para(b, term_inlines, ctx.width, indent, nil, ctx)
        for _, child in ipairs(entry.def) do
            render_block(b, child, ctx, indent .. "  ")
        end
    end
    b:blank()
end

-- 図を描画する
local function render_figure(b, block, ctx, indent)
    indent = indent or ""
    b:blank()
    if block.title and block.title ~= "" then
        b:start(indent)
        b:append(block.title, { "meta" })
        b:flush()
    end
    for line in ((block.text or "") .. "\n"):gmatch("(.-)\n") do
        b:raw(indent .. line)
    end
    b:blank()
end

-- 表を描画する
local function render_table(b, block, ctx, indent)
    indent = indent or ""
    b:blank()
    if block.title and block.title ~= "" then
        b:start(indent)
        b:append(block.title, { "meta" })
        b:flush()
    end

    -- 列幅を計算する
    local col_widths = {}
    for _, row in ipairs(block.rows) do
        for ci, cell in ipairs(row) do
            local w = util.display_width(plain_text(cell.inlines, ctx))
            if not col_widths[ci] or w > col_widths[ci] then
                col_widths[ci] = w
            end
        end
    end

    for ri, row in ipairs(block.rows) do
        b:start(indent)
        for ci, cell in ipairs(row) do
            if ci > 1 then
                b:append(" | ")
            end
            append_inlines(b, cell.inlines, ctx)
            local pad = (col_widths[ci] or 0) - util.display_width(plain_text(cell.inlines, ctx))
            if pad > 0 then
                b:append(string.rep(" ", pad))
            end
        end
        b:flush()
        -- ヘッダ行の下に区切り線を入れる
        if ri == 1 and row[1] and row[1].header then
            b:start(indent)
            local parts = {}
            for ci, width in ipairs(col_widths) do
                parts[#parts + 1] = string.rep("-", width)
            end
            b:append(table.concat(parts, "-+-"), { "meta" })
            b:flush()
        end
    end
    b:blank()
end

-- 参照エントリを描画する
local function render_citations(b, block, ctx, indent)
    indent = indent or ""
    for _, entry in ipairs(block.entries) do
        local inlines = {}
        local label = entry.display_label or entry.label or "?"
        inlines[#inlines + 1] = { type = "text", text = "[" .. label .. "] " }
        if entry.title then
            inlines[#inlines + 1] = { type = "text", text = entry.title .. ". " }
        end
        if #entry.authors > 0 then
            inlines[#inlines + 1] = { type = "text", text = table.concat(entry.authors, ", ") .. ". " }
        end
        if entry.year then
            local date = tostring(entry.year)
            if entry.month then
                date = entry.month .. " " .. date
            end
            inlines[#inlines + 1] = { type = "text", text = date .. ". " }
        end
        local line = b:line_no()
        render_para(b, inlines, ctx.width, indent, nil, ctx)
        if entry.label then
            ctx.reference_lines = ctx.reference_lines or {}
            ctx.reference_lines[entry.label] = line
        end
    end
    b:blank()
end

-- ブロック1つを描画する
render_block = function(b, block, ctx, indent)
    indent = indent or ""
    if block.type == "para" then
        render_para(b, block.inlines, ctx.width, indent, nil, ctx)
        b:blank()
    elseif block.type == "list" then
        render_list(b, block, ctx, indent)
    elseif block.type == "dl" then
        render_dl(b, block, ctx, indent)
    elseif block.type == "figure" then
        render_figure(b, block, ctx, indent)
    elseif block.type == "table" then
        render_table(b, block, ctx, indent)
    elseif block.type == "citations" then
        render_citations(b, block, ctx, indent)
    elseif block.type == "code" then
        b:blank()
        for line in ((block.text or "") .. "\n"):gmatch("(.-)\n") do
            b:raw(indent .. line)
        end
        b:blank()
    elseif block.type == "quote" then
        for _, child in ipairs(block.blocks) do
            render_block(b, child, ctx, indent .. "  ")
        end
    end
end

-- 付録番号を表示用に整形する
local function format_number(number, depth)
    if not number then
        return nil
    end
    local appendix = number:match("^appendix%.(.+)$")
    if appendix then
        if depth == 1 then
            return "Appendix " .. appendix:upper()
        end
        return appendix:upper()
    end
    return number
end

-- セクションを再帰的に描画する
local function render_sections(b, sections, ctx, rel, indent)
    indent = indent or ""
    for _, section in ipairs(sections) do
        b:blank()
        local line = b:line_no()
        local heading_style = "heading" .. tostring(math.min(section.depth, 3))
        local text
        if section.numbered and section.number then
            text = format_number(section.number, section.depth) .. ".  " .. section.title
        else
            text = section.title
        end
        b:start(indent)
        b:append(text, { heading_style })
        b:flush()
        rel[section] = line

        for _, block in ipairs(section.blocks) do
            render_block(b, block, ctx, indent)
        end
        render_sections(b, section.sections, ctx, rel, indent)
    end
end

-- セクション一覧を文書順に平坦化する
local function collect_sections(sections, out)
    for _, section in ipairs(sections) do
        out[#out + 1] = section
        collect_sections(section.sections, out)
    end
end

-- 目次を描画する
local function render_toc(b, sections, toc_depth)
    b:blank()
    b:start()
    b:append("Table of Contents", { "heading2" })
    b:flush()
    b:blank()
    for _, section in ipairs(sections) do
        if section.toc and section.depth <= toc_depth then
            local indent = string.rep("  ", section.depth - 1)
            local label = (section.number and (format_number(section.number, section.depth) .. "  ") or "")
                .. section.title
            b:start(indent)
            local s, e = b:append(label, { "link" })
            if section.anchor then
                b:mark(s, e, nil, { kind = "link", target = section.anchor })
            end
            b:flush()
        end
    end
    b:blank()
end

-- ステータス文字列を整形する（INTERNET STANDARD → Internet Standard）
local function format_status(status)
    if not status or status == "" then
        return nil
    end
    return (status:lower():gsub("(%a)([%w']*)", function(first, rest)
        return first:upper() .. rest
    end))
end

-- 月の数値を名前に変換する
local MONTH_NAMES = {
    [1] = "January",
    [2] = "February",
    [3] = "March",
    [4] = "April",
    [5] = "May",
    [6] = "June",
    [7] = "July",
    [8] = "August",
    [9] = "September",
    [10] = "October",
    [11] = "November",
    [12] = "December",
}

local function format_month(value)
    local n = tonumber(value)
    if n then
        return MONTH_NAMES[n] or value
    end
    return value
end

-- front の日付を表示用に整形する
local function format_date(front, meta)
    if front.year then
        if front.month then
            return format_month(front.month) .. " " .. tostring(front.year)
        end
        return tostring(front.year)
    end
    local date = meta.date
    if date then
        local year, month = date:match("^(%d+)%-(%d+)$")
        if year then
            return format_month(tonumber(month)) .. " " .. year
        end
        return date
    end
    return nil
end

-- front matter を描画する
local function render_front(b, doc, opts, ctx)
    local front = doc.front
    local meta = opts.meta or {}

    local title = front.title
    if not title or title == "" then
        title = meta.title or ("RFC " .. tostring(doc.number))
    end
    b:start()
    b:append(title, { "heading1" })
    b:flush()

    local parts = {}
    parts[#parts + 1] = "RFC " .. tostring(doc.number or meta.number or "?")
    local status = format_status(meta.status)
    if status then
        parts[#parts + 1] = status
    end
    local date
    if front.year then
        date = format_date(front, meta)
    elseif meta.date then
        date = format_date(front, meta)
    end
    if date then
        parts[#parts + 1] = date
    end
    if meta.stream and meta.stream ~= "" then
        parts[#parts + 1] = meta.stream
    end
    b:start()
    b:append(table.concat(parts, "  ·  "), { "meta" })
    b:flush()

    local authors = front.authors
    if #authors == 0 and meta.authors then
        authors = meta.authors
    end
    if #authors > 0 then
        b:start()
        b:append("Authors: " .. table.concat(authors, ", "), { "meta" })
        b:flush()
    end
    b:blank()

    if #front.abstract > 0 then
        b:start()
        b:append("Abstract", { "heading2" })
        b:flush()
        b:blank()
        for _, block in ipairs(front.abstract) do
            render_block(b, block, ctx, "")
        end
    end

    -- ボイラープレート（status-of-memo / copyright など）
    if opts.show_boilerplate then
        for _, section in ipairs(front.sections) do
            b:blank()
            b:start()
            b:append(section.title, { "heading3" })
            b:flush()
            for _, block in ipairs(section.blocks) do
                render_block(b, block, ctx, "")
            end
        end
    end
end

-- 文書全体をレンダリングする
-- opts: { width, meta, show_boilerplate }
function M.render(doc, opts)
    opts = opts or {}
    local width = math.max(opts.width or 80, 20)

    local ctx = {
        width = width,
    }

    -- 目次・アンカー解決用に全セクションを平坦化
    local flat = {}
    collect_sections(doc.sections, flat)
    collect_sections(doc.back_references, flat)
    collect_sections(doc.back_sections, flat)

    -- 見出しのラベル（xref用）
    ctx.labels = {}
    for _, section in ipairs(flat) do
        local label = {
            kind = "section",
            number = section.number,
            title = section.title,
            depth = section.depth,
        }
        if section.anchor then
            ctx.labels[section.anchor] = label
        end
        -- HTMLでは div 側の id から参照されることがある
        for _, alias in ipairs(section.aliases or {}) do
            ctx.labels[alias] = label
        end
    end
    -- 参考文献のラベル（xref用）
    for _, section in ipairs(flat) do
        for _, block in ipairs(section.blocks) do
            if block.type == "citations" then
                for _, entry in ipairs(block.entries) do
                    if entry.label then
                        ctx.labels[entry.label] = {
                            kind = "reference",
                            label = entry.display_label or entry.label,
                        }
                    end
                end
            end
        end
    end

    local head = Builder.new()
    render_front(head, doc, opts, ctx)
    head:flush()

    local toc = Builder.new()
    local has_toc = opts.show_toc ~= false and #flat > 0
    if has_toc then
        render_toc(toc, flat, doc.toc_depth)
    end
    toc:flush()

    local body = Builder.new()
    local rel = {}
    render_sections(body, doc.sections, ctx, rel)
    render_sections(body, doc.back_references, ctx, rel)
    render_sections(body, doc.back_sections, ctx, rel)
    body:flush()

    -- 行を結合する
    local lines = {}
    local marks = {}
    local links = {}
    local body_offset = #head.lines + #toc.lines

    local function append_builder(source, offset)
        local start = #lines
        for _, line in ipairs(source.lines) do
            lines[#lines + 1] = line
        end
        for _, mark in ipairs(source.marks) do
            marks[#marks + 1] = {
                line = mark.line + offset,
                col = mark.col,
                end_col = mark.end_col,
                hl = mark.hl,
            }
        end
        for _, link in ipairs(source.links) do
            links[#links + 1] = {
                line = link.line + offset,
                col = link.col,
                end_col = link.end_col,
                user_data = link.user_data,
            }
        end
        return start
    end

    append_builder(head, 0)
    append_builder(toc, #head.lines)
    append_builder(body, body_offset)

    -- セクションの最終行番号を求める
    local sections = {}
    local section_by_anchor = {}
    for _, section in ipairs(flat) do
        if rel[section] then
            local entry = {
                anchor = section.anchor,
                number = section.number,
                title = section.title,
                depth = section.depth,
                line = body_offset + rel[section],
            }
            sections[#sections + 1] = entry
            if section.anchor then
                section_by_anchor[section.anchor] = entry
            end
            for _, alias in ipairs(section.aliases or {}) do
                section_by_anchor[alias] = entry
            end
        end
    end

    -- 参考文献の行番号
    local reference_lines = {}
    for label, line in pairs(ctx.reference_lines or {}) do
        reference_lines[label] = body_offset + line
    end

    return {
        lines = lines,
        marks = marks,
        links = links,
        sections = sections,
        section_by_anchor = section_by_anchor,
        reference_lines = reference_lines,
    }
end

return M
