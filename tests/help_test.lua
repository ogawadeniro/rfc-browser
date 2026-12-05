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

-- 履歴キーは <C-b>/<C-f> で表示する
local has_ctrl_b = false
local has_ctrl_f = false
for _, line in ipairs(lines) do
    if line:find("<C-b>", 1, true) then
        has_ctrl_b = true
    end
    if line:find("<C-f>", 1, true) then
        has_ctrl_f = true
    end
end
t.ok(has_ctrl_b, "help shows C-b")
t.ok(has_ctrl_f, "help shows C-f")

-- 修飾キーを含むキーは設定どおりに表示する
local has_prev_tab = false
for _, line in ipairs(lines) do
    if line:find("g<S-Tab>", 1, true) then
        has_prev_tab = true
    end
end
t.ok(has_prev_tab, "help shows g<S-Tab>")

-- もう一度呼ぶと閉じて元のウィンドウへ戻る
help.toggle(buf)
t.ok(not vim.api.nvim_win_is_valid(win), "help closes")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns to the body")

print("help_test: ok")
