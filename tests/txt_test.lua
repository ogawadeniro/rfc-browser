-- TXTフォールバックのレンダリングテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local render_txt = require("rfc-browser.render.txt")

local raw = table.concat({
    "RFC 9998                    Example RFC                  January 2024",
    "",
    "Network Working Group                                          A. Author",
    "Request for Comments: 9998",
    "",
    "",
    "                        Example Title",
    "",
    "Abstract",
    "",
    "   This is abstract text.",
    "",
    "1.  Introduction",
    "",
    "   Body text.",
    "",
    "69  decimal  (105  octal)  on  the  serving  host.",
    "",
    "0  and  511  bytes of data.",
    "",
    "0         Not defined, see error message (if any).",
    "",
    "1.1.  Details",
    "",
    "   More text.",
    "                                           [Page 1]",
    "\fRFC 9998                    Example RFC                  January 2024",
    "",
    "2.  Second Section",
    "",
    "   Second body.",
    "                                           [Page 2]",
    "",
}, "\n")

local doc = {
    number = 9998,
    format = "txt",
    raw = raw,
    meta = {
        title = "Example RFC",
        status = "INFORMATIONAL",
        date = "2024-01",
        authors = { "A. Author" },
    },
}

local result = render_txt.render(doc, { width = 80 })

t.eq(result.lines[1], "Example RFC", "title")
local function find_line(needle)
    for i, line in ipairs(result.lines) do
        if line:find(needle, 1, true) then
            return i
        end
    end
end
t.ok(find_line("Abstract"), "abstract remains")
t.eq(#result.sections, 3, "sections")
t.eq(result.sections[1].number, "1", "section number")
t.eq(result.sections[1].title, "Introduction", "section title")
t.eq(result.sections[2].number, "1.1", "subsection number")
t.eq(result.sections[3].number, "2", "second section")

-- 数字で始まる本文を目次にしないこと
t.ok(find_line("69  decimal"), "numeric body remains")
t.ok(find_line("0         Not defined"), "error code body remains")

for _, line in ipairs(result.lines) do
    t.ok(not line:find("%[Page"), "page footer removed")
    t.ok(not line:find("\f", 1, true), "form feed removed")
    t.ok(not line:find("Request for Comments", 1, true), "header removed")
end

print("txt_test: ok")
