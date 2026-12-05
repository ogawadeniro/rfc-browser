-- フィルターウィンドウのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local filter = require("rfc-browser.ui.filter")

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local function lines()
    return vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, -1, false)
end

local parent = vim.api.nvim_get_current_win()
local result = nil
filter.open(
    { statuses = {}, streams = {}, hide_obsoleted = false },
    { "INTERNET STANDARD", "PROPOSED STANDARD" },
    { "IETF", "Legacy" },
    function(value)
        result = value
    end
)

local win = vim.api.nvim_get_current_win()
local cfg = vim.api.nvim_win_get_config(win)
t.eq(cfg.relative, "editor", "filter is floating")
t.eq(cfg.zindex, 40, "filter is above RFCBrowser content")
t.contains(lines()[1], "Obsoleted", "obsoleted section")
t.contains(lines()[2], "[ ] Hide obsoleted", "hide obsoleted unchecked")
t.contains(table.concat(lines(), "\n"), "Status", "status section")
t.contains(table.concat(lines(), "\n"), "Stream", "stream section")
t.contains(table.concat(lines(), "\n"), "Clear filters", "clear button")
t.ok(not table.concat(lines(), "\n"):find("Space toggle", 1, true), "help is outside filter buffer")

local help_win = nil
for _, candidate in ipairs(vim.api.nvim_list_wins()) do
    local candidate_cfg = vim.api.nvim_win_get_config(candidate)
    if candidate ~= win and candidate_cfg.relative == "editor" then
        local help_line = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(candidate), 0, 1, false)[1] or ""
        if help_line:find("toggle", 1, true) then
            help_win = candidate
            break
        end
    end
end
t.ok(help_win, "help bar exists")
t.eq(vim.api.nvim_win_get_config(help_win).zindex, 41, "help bar is just above the filter")
t.eq(vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(help_win)), 2, "help bar has two lines")

-- Spaceでトグル
press("<Space>")
t.contains(lines()[2], "[x] Hide obsoleted", "hide obsoleted checked")
press("j")
press("<Space>")
t.contains(lines()[5], "[x] INTERNET STANDARD", "status checked")
press("j")
press("<Space>")
t.contains(lines()[6], "[x] PROPOSED STANDARD", "second status checked")

-- Enterで決定
press("<CR>")
t.ok(result, "filter applied")
t.eq(result.hide_obsoleted, true, "hide obsoleted value")
t.eq(#result.statuses, 2, "selected status count")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after apply")

-- Clearボタンはクリアして開いたまま
result = nil
filter.open(
    { statuses = { "INTERNET STANDARD" }, streams = { "IETF" }, hide_obsoleted = true },
    { "INTERNET STANDARD", "PROPOSED STANDARD" },
    { "IETF", "Legacy" },
    function(value)
        result = value
    end
)
press("G")
press("<Space>")
t.ok(vim.api.nvim_win_is_valid(vim.api.nvim_get_current_win()), "clear keeps filter open")
t.contains(lines()[2], "[ ] Hide obsoleted", "clear resets hide obsoleted")
t.contains(table.concat(lines(), "\n"), "[ ] INTERNET STANDARD", "clear resets status")
t.contains(table.concat(lines(), "\n"), "[ ] IETF", "clear resets stream")
press("<CR>")
t.ok(result, "cleared filter applied")
t.eq(#result.statuses, 0, "cleared statuses")
t.eq(#result.streams, 0, "cleared streams")
t.eq(result.hide_obsoleted, false, "cleared hide obsoleted")

-- 選択解除して適用できる
result = nil
filter.open(
    { statuses = { "INTERNET STANDARD", "PROPOSED STANDARD" }, streams = {}, hide_obsoleted = false },
    { "INTERNET STANDARD", "PROPOSED STANDARD" },
    { "IETF" },
    function(value)
        result = value
    end
)
press("j")
press("<Space>")
press("<CR>")
t.ok(result, "deselected filter applied")
t.eq(#result.statuses, 1, "deselected status removed")
t.eq(result.statuses[1], "PROPOSED STANDARD", "remaining status")

-- Escでキャンセル
result = "not nil"
filter.open(
    { statuses = {}, streams = {}, hide_obsoleted = false },
    { "INTERNET STANDARD" },
    { "IETF" },
    function(value)
        result = value
    end
)
press("<Esc>")
t.eq(result, nil, "filter cancel")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns after cancel")

print("filter_test: ok")
