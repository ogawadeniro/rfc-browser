-- 確認プロンプトのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local confirm = require("rfc-browser.ui.confirm")

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local parent = vim.api.nvim_get_current_win()
local choice = nil
confirm.ask("テストしますか？", function(value)
    choice = value
end)

local win = vim.api.nvim_get_current_win()
local cfg = vim.api.nvim_win_get_config(win)
t.eq(cfg.relative, "editor", "confirm is floating")
t.eq(cfg.zindex, 200, "confirm is above RFCBrowser windows")
t.eq(cfg.focusable, true, "confirm is focusable")
local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, -1, false)
t.contains(lines[1], "テストしますか", "confirm prompt")
t.contains(lines[3], "はい", "confirm yes")
t.contains(lines[3], "いいえ", "confirm no")

press("y")
t.eq(choice, "はい", "yes choice")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after yes")

choice = nil
confirm.ask("もう一度？", function(value)
    choice = value
end)
press("n")
t.eq(choice, "いいえ", "no choice")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after no")

print("confirm_test: ok")
