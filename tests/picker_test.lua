-- 選択プロンプトのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local picker = require("rfc-browser.ui.picker")

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local parent = vim.api.nvim_get_current_win()
local choice = nil
picker.pick({ "A", "B", "C" }, { title = "Test" }, function(value)
    choice = value
end)

local win = vim.api.nvim_get_current_win()
local cfg = vim.api.nvim_win_get_config(win)
t.eq(cfg.relative, "editor", "picker is floating")
t.eq(cfg.zindex, 200, "picker is above RFCBrowser windows")
t.eq(vim.wo[win].cursorline, true, "picker has cursorline")
t.eq(vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, -1, false)[2], "B", "picker items")

press("j")
press("<CR>")
t.eq(choice, "B", "picker selection")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after pick")

choice = "not nil"
picker.pick({ "A", "B" }, { title = "Cancel" }, function(value)
    choice = value
end)
press("<Esc>")
t.eq(choice, nil, "picker cancel")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after cancel")

print("picker_test: ok")
