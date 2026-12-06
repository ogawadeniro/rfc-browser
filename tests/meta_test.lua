-- RFCメタデータパネルのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.o.columns = 120
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

config.setup({
    state_file = vim.fn.tempname() .. "/state.json",
    cache_dir = vim.fn.tempname(),
})

local index = require("rfc-browser.core.index")
index._set({
    ["100"] = {
        number = 100,
        doc_id = "RFC100",
        title = "Old Protocol",
        status = "INFORMATIONAL",
        stream = "IETF",
        date = "1990-01",
        authors = { "A. Author" },
        area = "Applications",
        wg = "oldwg",
        doi = "10.17487/RFC0100",
        page_count = 12,
        formats = { TXT = true },
        obsoletes = { "RFC40" },
        updates = { "RFC50" },
    },
    ["40"] = { number = 40, title = "Ancient" },
    ["50"] = { number = 50, title = "Older Update" },
    ["200"] = { number = 200, doc_id = "RFC200", title = "New Protocol", obsoletes = { "RFC100" } },
    ["300"] = { number = 300, doc_id = "RFC300", title = "Patch", updates = { "RFC100" } },
    ["500"] = {
        number = 500,
        doc_id = "RFC500",
        title = "Many Relations",
        authors = { "A. One", "B. Two", "C. Three", "D. Four", "E. Five", "F. Six" },
        obsoletes = {
            "RFC1", "RFC2", "RFC3", "RFC4", "RFC5", "RFC6",
            "RFC7", "RFC8", "RFC9", "RFC10", "RFC11", "RFC12",
        },
    },
})

local meta = require("rfc-browser.ui.meta")

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local function find_line(lines, needle)
    for i, line in ipairs(lines) do
        if line:find(needle, 1, true) then
            return i
        end
    end
end

local function link_for(links, number)
    for _, link in ipairs(links) do
        if link.number == number then
            return link
        end
    end
end

-- 直接の関連と逆参照が取得できること
local related = index.related(100)
t.eq(related.obsoletes[1], 40, "direct obsoletes")
t.eq(related.updates[1], 50, "direct updates")
t.eq(related.obsoleted_by[1], 200, "reverse obsoleted_by")
t.eq(related.updated_by[1], 300, "reverse updated_by")

-- パネルの内容
local doc = {
    number = 100,
    format = "txt",
    meta = index.get(100),
    ast = { front = { title = "Old Protocol" } },
}
local lines, marks, links = meta._build(doc, 80)
local text = table.concat(lines, "\n")
t.ok(find_line(lines, "RFC 100  Old Protocol"), "title line")
t.ok(text:find("Status", 1, true), "status field")
t.ok(text:find("INFORMATIONAL", 1, true), "status value")
t.ok(text:find("Authors", 1, true), "authors field")
t.ok(text:find("A. Author", 1, true), "authors value")
t.ok(text:find("Working group", 1, true), "working group field")
t.ok(text:find("10.17487/RFC0100", 1, true), "doi value")
t.ok(text:find("Obsoletes", 1, true), "obsoletes label")
t.ok(text:find("Obsoleted by", 1, true), "obsoleted by label")
t.ok(text:find("Updated by", 1, true), "updated by label")
t.ok(#marks > 0, "metadata marks")

-- 関連RFCのリンク位置
local obsolete_line = find_line(lines, "Obsoletes")
local link40 = link_for(links, 40)
t.ok(link40, "obsoletes link")
t.eq(link40.line, obsolete_line, "obsoletes link line")
t.eq(link40.start_col, 14, "obsoletes link starts at the value column")
t.eq(link40.end_col, 20, "obsoletes link ends after the number")
t.ok(link_for(links, 50), "updates link")
t.ok(link_for(links, 200), "obsoleted by link")
t.ok(link_for(links, 300), "updated by link")

-- パネルを開いて閉じられること
local parent = vim.api.nvim_get_current_win()
local viewer_state = { doc = doc }
meta.open(viewer_state)
local win = vim.api.nvim_get_current_win()
t.ok(win ~= parent and vim.api.nvim_win_is_valid(win), "metadata window opens")
t.eq(vim.api.nvim_buf_get_lines(0, 0, -1, false)[1], "RFC 100  Old Protocol", "panel title")

-- ヘルプは1行で、g? / <CR> / <Esc>/q の順に並ぶこと
local panel = meta._current()
local help_lines = vim.api.nvim_buf_get_lines(panel.help.buf, 0, -1, false)
t.eq(#help_lines, 1, "metadata help has one line")
t.eq(panel.help.height, 1, "metadata help height is one")
local help_text = help_lines[1]
t.ok(help_text:find("help", 1, true) < help_text:find("open RFC", 1, true),
    "help comes before open RFC")
t.ok(help_text:find("open RFC", 1, true) < help_text:find("close", 1, true),
    "open RFC comes before close")

-- リンクのハイライトが値の先頭から始まること
local link_mark = nil
for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
    if mark[4].hl_group == "RfcBrowserMetaLink"
        and mark[2] == obsolete_line - 1 and mark[3] == 14 then
        link_mark = mark
    end
end
t.ok(link_mark, "link highlight starts at the value column")
t.eq(link_mark[4].end_col, 20, "link highlight ends after the number")

-- 関連RFCの上で <CR> を押すとそのRFCを開くこと
local link200 = link_for(links, 200)
vim.api.nvim_win_set_cursor(win, { link200.line, link200.start_col })
local opened = nil
local rfc_browser = require("rfc-browser")
local original_open = rfc_browser.open
rfc_browser.open = function(number)
    opened = number
end
press("<CR>")
rfc_browser.open = original_open
t.eq(opened, 200, "<CR> opens the related RFC")
t.ok(not vim.api.nvim_win_is_valid(win), "panel closes after opening a related RFC")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after opening a related RFC")

-- q でも閉じられること
meta.open(viewer_state)
local win2 = vim.api.nvim_get_current_win()
press("q")
t.ok(not vim.api.nvim_win_is_valid(win2), "q closes the metadata panel")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after q")

-- メタデータが無い場合でもタイトルは出すこと
local bare = {
    number = 999,
    format = "txt",
    ast = { front = { title = "Bare Document" } },
}
local bare_lines = meta._build(bare, 80)
t.ok(find_line(bare_lines, "RFC 999  Bare Document"), "bare title")

-- 長い値と関連リストは折り返してインデントすること
local wrap_doc = {
    number = 500,
    format = "txt",
    meta = index.get(500),
    ast = { front = { title = "Many Relations" } },
}
local wrapped_lines, _, wrapped_links = meta._build(wrap_doc, 50)
local obs_line = find_line(wrapped_lines, "Obsoletes")
t.ok(obs_line, "obsoletes label")
t.ok(wrapped_lines[obs_line + 1]
    and wrapped_lines[obs_line + 1]:sub(1, 14) == string.rep(" ", 14),
    "relation continuation is indented")
local authors_line = find_line(wrapped_lines, "Authors")
t.ok(wrapped_lines[authors_line + 1]
    and wrapped_lines[authors_line + 1]:sub(1, 14) == string.rep(" ", 14),
    "field continuation is indented")
t.eq(find_line(wrapped_lines, "…"), nil, "metadata is not truncated")

local continuation_link = nil
for _, link in ipairs(wrapped_links) do
    if link.line > obs_line and link.start_col == 14 then
        continuation_link = link
        break
    end
end
t.ok(continuation_link, "wrapped relation keeps a link on the continuation line")

print("meta_test: ok")
