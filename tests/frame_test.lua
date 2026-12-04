-- RFCBrowser外枠のサイズ計算テスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")
local frame = require("rfc-browser.ui.frame")

vim.o.columns = 100
vim.o.lines = 30
vim.o.cmdheight = 1

config.setup({ window_percent = 100 })
local full = frame.layout()
t.eq(full.row, 0, "full frame row")
t.eq(full.col, 0, "full frame col")
t.eq(full.width, 98, "full frame width")
t.eq(full.height, 27, "full frame height")
t.eq(full.inner.top, 1, "full inner top")
t.eq(full.inner.bottom, 27, "full inner bottom")
t.eq(full.inner.left, 1, "full inner left")
t.eq(full.inner.right, 98, "full inner right")

config.setup({ window_percent = 50 })
local half = frame.layout()
t.eq(half.width, 48, "half frame width")
t.eq(half.height, 12, "half frame height")
t.eq(half.row, 7, "half frame row")
t.eq(half.col, 25, "half frame col")
t.eq(half.inner.width, 48, "half inner width")
t.eq(half.inner.height, 12, "half inner height")

print("frame_test: ok")
