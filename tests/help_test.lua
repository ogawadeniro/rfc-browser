-- キーマップヘルプウィンドウのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local viewer = require("rfc-browser.ui.viewer")
local help = require("rfc-browser.ui.help")

local doc = {
    number = 9999,
    format = "xml",
    meta = { title = "Sample RFC" },
    ast = ast.parse(parser.parse(t.fixture(root, "sample.xml"))),
}
local buf = viewer.show(doc, {})
local state = viewer.states[buf]
local parent = state.body_win

-- g? が本文バッファに設定されていること
local has_help_key = false
for _, map in ipairs(vim.api.nvim_buf_get_keymap(state.body_buf, "n")) do
    if map.lhs == "g?" then
        has_help_key = true
    end
end
t.ok(has_help_key, "body has g? keymap")

-- ヘルプを開く
help.toggle(buf)
local win = vim.api.nvim_get_current_win()
t.ok(win ~= parent, "help opens a floating window")
local cfg = vim.api.nvim_win_get_config(win)
t.eq(cfg.relative, "editor", "help is floating")

local title = {}
for _, chunk in ipairs(cfg.title or {}) do
    title[#title + 1] = tostring(chunk[1] or "")
end
t.contains(table.concat(title), "Keymaps", "help title")

-- バッファのキーマップが一覧に載っていること
local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, -1, false)
t.ok(#lines > 0, "help has lines")
local has_follow = false
local has_history = false
for _, line in ipairs(lines) do
    if line:find("Follow link", 1, true) then
        has_follow = true
    end
    if line:find("Jump back", 1, true) then
        has_history = true
    end
end
t.ok(has_follow, "help lists follow link")
t.ok(has_history, "help lists jump back")

-- キーは設定側の表記（小文字の <C-i>）で表示する
local has_lower_ctrl_i = false
local has_upper_ctrl_i = false
for _, line in ipairs(lines) do
    if line:find("<C-i>", 1, true) then
        has_lower_ctrl_i = true
    end
    if line:find("<C-I>", 1, true) then
        has_upper_ctrl_i = true
    end
end
t.ok(has_lower_ctrl_i, "help shows lowercase C-i")
t.ok(not has_upper_ctrl_i, "help does not show uppercase C-I")

-- 大文字を含むキーはそのまま表示する
local has_upper_gT = false
for _, line in ipairs(lines) do
    if line:find("gT", 1, true) then
        has_upper_gT = true
    end
end
t.ok(has_upper_gT, "help keeps gT uppercase")

-- もう一度呼ぶと閉じて元のウィンドウへ戻る
help.toggle(buf)
t.ok(not vim.api.nvim_win_is_valid(win), "help closes")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns to the body")

print("help_test: ok")
