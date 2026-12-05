-- XML本文のレンダリングテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local render = require("rfc-browser.render.text")

local function find_line(result, needle)
    for i, line in ipairs(result.lines) do
        if line:find(needle, 1, true) then
            return i, line
        end
    end
end

local doc = ast.parse(parser.parse(t.fixture(root, "sample.xml")))
local result = render.render(doc, {
    width = 60,
    meta = {
        status = "PROPOSED STANDARD",
        date = "2024-01",
        stream = "IETF",
        authors = { "Alice Example", "Bob Example" },
    },
})

t.eq(doc.number, 9999, "doc number")
t.eq(result.lines[1], "Sample RFC", "title line")
t.contains(result.lines[2], "Proposed Standard", "status formatting")

local intro_line = find_line(result, "1.  Introduction")
t.ok(intro_line, "introduction heading")
t.eq(intro_line, result.section_by_anchor.intro.line, "introduction anchor line")
t.ok(find_line(result, "1.1.  Details"), "details heading")
t.eq(result.section_by_anchor.details.number, "1.1", "details number")

-- xref の表示
t.ok(find_line(result, "See Section 1.1 and [RFC 2119]."), "xref rendering")
t.ok(find_line(result, "This paragraph refers to the figure."), "xref with text")

-- リスト
t.ok(find_line(result, "- First item with bold text."), "list item")
t.ok(find_line(result, "- Second item."), "list item 2")

-- 図は折り返さず保持する
t.ok(find_line(result, "+---+"), "artwork line 1")
t.ok(find_line(result, "| x |"), "artwork line 2")

-- 表
t.ok(find_line(result, "Name  | Value"), "table header")
t.ok(find_line(result, "------+------"), "table separator")
t.ok(find_line(result, "alpha | 1"), "table row")

-- 参考文献
t.ok(find_line(result, "[RFC 2119] Key words for use in RFCs."), "citation")
t.ok(result.reference_lines.RFC2119, "reference line map")

-- リンク情報
local targets = {}
for _, link in ipairs(result.links) do
    targets[link.user_data.target] = true
end
t.ok(targets.details, "section link")
t.ok(targets.RFC2119, "reference link")

-- TOC が本文より前にある
local toc_line = find_line(result, "Table of Contents")
t.ok(toc_line and toc_line < result.section_by_anchor.intro.line, "toc before body")

-- 段落は幅を超えない（artwork/table以外）
for _, line in ipairs(result.lines) do
    if line:find(" +---+", 1, true) or line:find("|", 1, true) or line:find("----", 1, true) then
        goto continue
    end
    t.ok(vim.fn.strdisplaywidth(line) <= 60, "line width: " .. line)
    ::continue::
end

-- 文書構造にない RFC 参照もリンクになる
local Builder = render.Builder
local b = Builder.new()
b:append("See RFC 0952 and RFC 783.", {})
b:flush()
t.eq(#b.links, 2, "text RFC references become links")
t.eq(b.links[1].user_data.target, "RFC 0952", "first text RFC link")
t.eq(b.links[2].user_data.target, "RFC 783", "second text RFC link")
local link_ui = require("rfc-browser.core.link")
t.ok(link_ui.is_followable({}, b.links[1].user_data.target), "text RFC link is followable")
t.ok(link_ui.is_external(b.links[1].user_data.target), "text RFC link is external")

print("render_test: ok")
