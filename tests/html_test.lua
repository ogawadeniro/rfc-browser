-- RFC HTML本文のAST変換テスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")

local html_ast = require("rfc-browser.html.ast")
local render_text = require("rfc-browser.render.text")

local meta = {
    number = 9999,
    title = "Sample HTML RFC",
    authors = { "A. Author" },
    year = 2000,
    month = 1,
    date = "2000-01",
}
local raw = t.fixture(root, "sample.html")
local doc = html_ast.parse(raw, meta)

t.eq(doc.front.title, "Sample HTML RFC", "front title")
t.eq(#doc.front.abstract, 1, "abstract blocks")
t.eq(#doc.sections, 2, "section count")
t.eq(doc.sections[1].title, "Introduction", "section title")
t.eq(doc.sections[1].number, "1", "section number")
t.eq(doc.sections[1].anchor, "section-1", "section anchor")
t.eq(doc.sections[1].aliases[1], "introduction.body", "wrapper alias")

-- 段落・リスト・pre・表がASTに入っていること
local types = {}
for _, block in ipairs(doc.sections[1].blocks) do
    types[block.type] = (types[block.type] or 0) + 1
end
t.eq(types.para, 1, "paragraph")
t.eq(types.list, 1, "list")
t.eq(types.figure, 1, "pre figure")
t.eq(types.table, 1, "table")

-- 参考文献が引用として解析されること
local citations = doc.sections[2].blocks[1]
t.eq(citations.type, "citations", "references block")
t.eq(citations.entries[1].label, "RFC1", "reference label")
t.eq(citations.entries[1].title, "A Title", "reference title")
t.eq(citations.entries[1].authors[1], "A. Author", "reference author")
t.eq(citations.entries[1].year, "2000", "reference year")
t.eq(citations.entries[1].month, "January", "reference month")

-- レンダリング結果に本文が含まれること
local result = render_text.render(doc, {
    width = 60,
    meta = meta,
    show_toc = false,
})
local text = table.concat(result.lines, "\n")
t.contains(text, "Sample HTML RFC", "rendered title")
t.contains(text, "Introduction", "rendered heading")
t.contains(text, "Hello world", "rendered paragraph")
t.contains(text, "One", "rendered list")
t.contains(text, "Table 1", "rendered table title")
t.contains(text, "[RFC1]", "rendered reference")
t.eq(result.sections[1].anchor, "section-1", "rendered section")
t.ok(result.section_by_anchor["introduction.body"], "rendered alias")

local has_external = false
for _, link in ipairs(result.links) do
    if link.user_data.external and link.user_data.target == "https://example.com/spec" then
        has_external = true
    end
end
t.ok(has_external, "external link")

print("html_test: ok")
