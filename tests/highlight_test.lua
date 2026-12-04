-- RFC本文の意味のある文字列ハイライトのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local highlight = require("rfc-browser.render.highlight")

local lines = {
    "MUST do this.",
    "This SHOULD work.",
    "NOT RECOMMENDED here.",
    "See [RFC2119] and Section 5.2.",
    "code MUST NOT",
    "lowercase must should may.",
    "MUST NOT do that.",
}
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
local ns = vim.api.nvim_create_namespace("rfc-browser-highlight-test")
highlight.apply(buf, {
    lines = lines,
    marks = { { line = 5, hl = "RfcBrowserCode" } },
}, ns)

local function marks_on(line)
    local out = {}
    for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, { line - 1, 0 }, { line - 1, -1 }, { details = true })) do
        out[#out + 1] = {
            col = mark[3],
            end_col = mark[4].end_col,
            hl = mark[4].hl_group,
        }
    end
    return out
end

local must = marks_on(1)
t.eq(#must, 1, "must count")
t.eq(must[1].hl, "RfcBrowserRequirementMust", "must highlight")
t.eq(must[1].col, 0, "must start")
t.eq(must[1].end_col, 4, "must end")

local should = marks_on(2)
t.eq(#should, 1, "should count")
t.eq(should[1].hl, "RfcBrowserRequirementShould", "should highlight")

local not_recommended = marks_on(3)
t.eq(#not_recommended, 1, "not recommended phrase count")
t.eq(not_recommended[1].hl, "RfcBrowserRequirementShould", "not recommended highlight")
t.eq(not_recommended[1].end_col, 15, "not recommended end")

local refs = marks_on(4)
t.eq(#refs, 2, "reference count")
t.eq(refs[1].hl, "RfcBrowserReference", "reference highlight")

t.eq(#marks_on(5), 0, "code line skipped")
t.eq(#marks_on(6), 0, "lowercase skipped")

local phrase = marks_on(7)
t.eq(#phrase, 1, "must not phrase count")
t.eq(phrase[1].hl, "RfcBrowserRequirementMust", "must not highlight")
t.eq(phrase[1].end_col, 8, "must not end")

vim.api.nvim_buf_delete(buf, { force = true })
print("highlight_test: ok")
