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
t.eq(#marks, 1, "footer uses one highlight for the whole line")
t.eq(marks[1][4].hl_group, "RfcBrowserFooterDesc", "footer uses the inactive tab color")

-- items は設定の keymaps テーブルから作る
local items = footer.items({ "follow" }, "list")
t.eq(#items, 1, "items builds from configured keys")
t.eq(items[1].key, "<CR>", "items uses the configured key")
t.eq(items[1].desc, "open", "items uses the configured help")

-- バッファ固有の説明も設定から取る
local body_items = footer.items({ "next_window" }, "body")
t.eq(body_items[1].desc, "toc", "items uses the context help")

-- ペアのキーは1項目にまとめる
local paired = footer.items({ "next_window", "prev_window" }, "body")
t.eq(#paired, 1, "paired keys are merged")
t.eq(paired[1].key, "<C-n>/<C-p>", "paired key is joined")
t.eq(paired[1].desc, "toc", "paired description")

vim.api.nvim_buf_delete(f.buf, { force = true })
print("footer_test: ok")
