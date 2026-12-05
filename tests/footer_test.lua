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
t.eq(line, " <CR>:open x:close", "items use key:description separated by a space")

local marks = vim.api.nvim_buf_get_extmarks(f.buf, footer.namespace, 0, -1, { details = true })
t.eq(#marks, 2, "each item has its own highlight")
t.eq(marks[1][4].hl_group, "RfcBrowserFooterDesc", "first item uses the inactive tab color")
t.eq(marks[2][4].hl_group, "RfcBrowserFooterDesc", "second item uses the inactive tab color")
-- 項目間のスペースは着色しない
t.eq(marks[1][4].end_col, 10, "first item ends before the space")
t.eq(marks[2][3], 11, "second item starts after the space")

-- 共通キーが先頭に並び、バッファ固有キーが後ろに来る
local items = footer.items("list", { "filters" })
t.eq(items[1].key, "g?", "common keys come first")
t.eq(items[#items].key, "f", "buffer-specific keys come last")
t.eq(#items, #footer.COMMON - 2, "common and specific keys are merged")

-- バッファ固有の説明も設定から取る
local body_items = footer.items("body", {})
local body_next
for _, item in ipairs(body_items) do
    if item.key == "<Tab>/<S-Tab>" then
        body_next = item
    end
end
t.ok(body_next, "paired key is joined")
t.eq(body_next.desc, "toc", "items uses the context help")

-- 既定の説明は switch window
local default_items = footer.items(nil, {})
local default_next
for _, item in ipairs(default_items) do
    if item.key == "<Tab>/<S-Tab>" then
        default_next = item
    end
end
t.ok(default_next, "paired key is joined for the default context")
t.eq(default_next.desc, "switch window", "items uses the default help")

vim.api.nvim_buf_delete(f.buf, { force = true })
print("footer_test: ok")
