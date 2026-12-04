-- RFCBrowser のフローティングウィンドウの重なり順のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local z = require("rfc-browser.ui.zindex")

t.eq(z.FRAME, 10, "frame layer")
t.eq(z.CONTENT, 20, "content layer")
t.eq(z.CHROME, 30, "chrome layer")
t.eq(z.MODAL, 40, "modal layer")
t.eq(z.MODAL_HELP, 41, "modal help layer")

t.ok(z.FRAME < z.CONTENT, "frame is behind content")
t.ok(z.CONTENT < z.CHROME, "content is behind chrome")
t.ok(z.CHROME < z.MODAL, "chrome is behind the filter")
t.ok(z.MODAL < z.MODAL_HELP, "filter help is above the filter")

-- 通知や他のプラグインのフロート（50 前後）より下に置く
t.ok(z.MODAL_HELP < 50, "all windows stay below notifications")

print("zindex_test: ok")
