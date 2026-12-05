-- フッターのキーと説明の色分けのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local footer = require("rfc-browser.ui.footer")

local f = footer.open({
    row = 0,
    col = 0,
    width = 40,
    items = {
        { key = "<CR>", desc = "open" },
        { key = "x", desc = "close" },
    },
})
local line = vim.api.nvim_buf_get_lines(f.buf, 0, 1, false)[1]
t.eq(line, " <CR>  open x  close", "items are two-tone chips")

local marks = vim.api.nvim_buf_get_extmarks(f.buf, footer.namespace, 0, -1, { details = true })
t.eq(#marks, 8, "each chip has a corner, key, description, and corner")
t.eq(marks[1][4].hl_group, "RfcBrowserFooterChipKey", "left corner")
t.eq(marks[2][4].hl_group, "RfcBrowserFooterKey", "key side")
t.eq(marks[3][4].hl_group, "RfcBrowserFooterDesc", "description side")
t.eq(marks[4][4].hl_group, "RfcBrowserFooterChipDesc", "right corner")

-- 角の色はそれぞれの側の背景色と同じ
local key_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserFooterKey" })
local chip_key_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserFooterChipKey" })
t.eq(chip_key_hl.fg, key_hl.bg, "left corner matches the key background")

local desc_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserFooterDesc" })
local chip_desc_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserFooterChipDesc" })
t.eq(chip_desc_hl.fg, desc_hl.bg, "right corner matches the description background")
t.ok(desc_hl.bg ~= nil, "description side has a background")
t.ok(chip_desc_hl.fg ~= nil, "right corner has a color")

-- キー配列から項目を作る
local items = footer.items({ "help", "follow", "next_window" }, "body")
t.eq(items[1].key, "g?", "first item")
t.eq(items[#items].key, "<Tab>/<S-Tab>", "paired key is last")
t.eq(#items, 3, "items are built")

-- バッファ固有の説明も設定から取る
local remove_items = footer.items({ "bookmark" }, "remove")
t.eq(remove_items[1].desc, "remove bookmark", "items uses the context help")

-- 既定の説明は switch window
local default_items = footer.items({ "next_window" })
t.eq(default_items[1].desc, "switch window", "items uses the default help")

-- 2行に分けて表示できる
footer.set_rows(f, {
    footer.items({ "help", "next_window" }, "body"),
    footer.items({ "follow", "next_section" }, "body"),
})
local lines = vim.api.nvim_buf_get_lines(f.buf, 0, -1, false)
t.eq(#lines, 2, "footer has two lines")
t.ok(lines[1]:find("g?", 1, true), "first line has help")
t.ok(lines[2]:find("follow link", 1, true), "second line has follow link")
t.ok(lines[2]:find("]]/[[", 1, true), "second line has section keys")

vim.api.nvim_buf_delete(f.buf, { force = true })
print("footer_test: ok")
